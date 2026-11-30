import SwiftUI
import PencilKit
import UIKit
import CoreData

// MARK: - SimpleCanvasHostingViewController Extension for Notes

extension SimpleCanvasHostingViewController {

    // Helper to access context
    private var viewContext: NSManagedObjectContext? {
        return PersistenceController.shared.container.viewContext
    }
    
    // MARK: - CloudKit Sync Helper
    
    func triggerCloudKitSync() {
        guard let context = viewContext else {
            print("VC Error: Core Data context unavailable for sync.")
            return
        }
        
        if context.hasChanges {
            do {
                try context.save()
                print("VC: Saved pending changes before triggering sync")
            } catch {
                print("VC Error: Failed to save context before sync: \(error)")
            }
        }
        
        PersistenceController.shared.triggerCloudKitSync { error in
            if let error = error {
                print("VC Error: Failed to trigger CloudKit sync: \(error)")
            } else {
                print("VC: Successfully triggered manual CloudKit sync")
            }
        }
    }

    // MARK: - Note Saved/Edited Handlers

    @objc func handleNoteSaved(_ notification: Notification) {
        print("VC: Received chapterNoteSaved notification.")
        guard let context = viewContext else {
            print("VC Error: Core Data context unavailable.")
            return
        }
        guard let userInfo = notification.userInfo,
              let noteBibleName = userInfo["bibleName"] as? String,
              let noteBook = userInfo["book"] as? String,
              let noteChapter = userInfo["chapter"] as? Int,
              let noteIDString = userInfo["noteID"] as? String,
              let noteID = UUID(uuidString: noteIDString),
              let noteText = userInfo["noteText"] as? String else {
            print("VC Error: Invalid userInfo in chapterNoteSaved notification (missing ID?).")
            return
        }

        guard noteBibleName == self.currentBibleName,
              noteBook == self.currentBook,
              noteChapter == self.currentChapter else {
            print("VC: Ignoring note saved notification for different chapter (\(noteBook) \(noteChapter)). Current: \(self.currentBook) \(self.currentChapter)")
            return
        }

        print("VC: Handling saved note for \(noteBook) \(noteChapter). ID: \(noteIDString)")

        autoPlaceNoteInCenter(noteID: noteID, text: noteText, context: context)
    }

    @objc func handleNoteEdited(_ notification: Notification) {
        guard let context = viewContext else {
            print("VC Error: Core Data context unavailable.")
            return
        }
        guard let userInfo = notification.userInfo,
              let noteIDString = userInfo["noteID"] as? String,
              let noteID = UUID(uuidString: noteIDString),
              let noteText = userInfo["noteText"] as? String,
              let noteBibleName = userInfo["bibleName"] as? String,
              let noteBook = userInfo["book"] as? String,
              let noteChapter = userInfo["chapter"] as? Int else {
            print("VC Error: Invalid userInfo in noteEdited notification")
            return
        }

        guard noteBibleName == self.currentBibleName,
              noteBook == self.currentBook,
              noteChapter == self.currentChapter else {
            print("VC: Ignoring note edited notification for different chapter")
            return
        }

        print("VC: Handling edited note ID: \(noteIDString). Text length: \(noteText.count)")

        context.perform {
            let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let noteToUpdate = results.first {
                    noteToUpdate.text = noteText
                    noteToUpdate.timestamp = Date()
                    try context.save()
                    print("VC: Updated note with ID: \(noteIDString) in Core Data")

                    DispatchQueue.main.async {
                        self.addNoteImageToCanvas(noteID: noteIDString, text: noteText, position: CGPoint(x: noteToUpdate.positionX, y: noteToUpdate.positionY))
                    }
                } else {
                    print("VC Error: Could not find note with ID \(noteIDString) in Core Data to update.")
                }
            } catch {
                print("VC Error: Failed to fetch or save updated note \(noteIDString): \(error)")
            }
        }
    }

    // MARK: - Note Placement & Display

    func autoPlaceNoteInCenter(noteID: UUID, text: String, context: NSManagedObjectContext) {
        guard let sv = scrollView, let container = containerView else {
            print("VC Error: Missing scrollView or containerView, cannot place note ID \(noteID).")
            return
        }

        let noteTextView = UITextView()
        if let descriptor = UIFont.systemFont(ofSize: 16, weight: .regular).fontDescriptor.withDesign(.serif) {
             noteTextView.font = UIFont(descriptor: descriptor, size: 16)
        } else {
             noteTextView.font = UIFont.systemFont(ofSize: 16, weight: .regular)
        }
        noteTextView.textColor = Color.canvasPrimaryText.toUIColor()
        noteTextView.backgroundColor = UIColor(Color.canvasBackgroundVariant.opacity(0.9))
        noteTextView.layer.cornerRadius = 8
        noteTextView.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        noteTextView.isEditable = false
        noteTextView.isScrollEnabled = false

        let maxWidth = min(currentFixedTextWidth * 0.8, 400)
        noteTextView.text = text
        let calculatedSize = noteTextView.sizeThatFits(CGSize(width: maxWidth, height: .greatestFiniteMagnitude))

        let scale = sv.zoomScale
        let contentOffset = sv.contentOffset
        let viewCenter = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        let containerX = (viewCenter.x + contentOffset.x) / scale - (calculatedSize.width / 2)
        let containerY = (viewCenter.y + contentOffset.y) / scale - (calculatedSize.height / 2)
        let containerPosition = CGPoint(x: containerX, y: containerY)

        context.perform {
            let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let noteToUpdate = results.first {
                    noteToUpdate.positionX = containerPosition.x
                    noteToUpdate.positionY = containerPosition.y
                    try context.save()
                    print("VC: Auto-placed and saved position for note ID \(noteID) at \(containerPosition)")

                    DispatchQueue.main.async {
                        self.addNoteImageToCanvas(noteID: noteID.uuidString, text: text, position: containerPosition)
                    }

                } else {
                    print("VC Error: Could not find note with ID \(noteID) in Core Data to save position.")
                }
            } catch {
                print("VC Error: Failed to fetch or save position for note \(noteID): \(error)")
            }
        }

        let feedback = UINotificationFeedbackGenerator()
        feedback.notificationOccurred(.success)

        DispatchQueue.main.async {
            let toast = UILabel()
            toast.text = "Note Added"
            toast.textAlignment = .center
            toast.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.8)
            toast.textColor = .white
            toast.font = UIFont.systemFont(ofSize: 14, weight: .medium)
            toast.layer.cornerRadius = 10
            toast.clipsToBounds = true
            toast.frame = CGRect(x: 0, y: 0, width: 120, height: 36)
            toast.center = CGPoint(x: self.view.bounds.midX, y: self.view.bounds.height - 100)
            self.view.addSubview(toast)

            UIView.animate(withDuration: 0.3, delay: 1.5, options: [], animations: {
                toast.alpha = 0
            }, completion: { _ in
                toast.removeFromSuperview()
            })
        }
    }

    // MARK: - Note Image Display

    func addNoteImageToCanvas(noteID: String, text: String, position: CGPoint) {
         guard let container = containerView else {
             print("VC Error: Container view is nil, cannot add note image for ID \(noteID).")
             return
         }

         if let existingView = noteImageViews[noteID] {
             print("VC: Removing existing note image view for ID \(noteID).")
             existingView.removeFromSuperview()
             noteImageViews.removeValue(forKey: noteID)
         }

         guard !text.isEmpty else {
             print("VC: Note text is empty for ID \(noteID), no image to add.")
             return
         }

         let noteTextView = UITextView()
         if let descriptor = UIFont.systemFont(ofSize: 16, weight: .regular).fontDescriptor.withDesign(.serif) {
              noteTextView.font = UIFont(descriptor: descriptor, size: 16)
         } else {
              noteTextView.font = UIFont.systemFont(ofSize: 16, weight: .regular)
         }
         noteTextView.textColor = Color.canvasPrimaryText.toUIColor()
         noteTextView.backgroundColor = UIColor(Color.canvasBackgroundVariant.opacity(0.9))
         noteTextView.layer.cornerRadius = 8
         noteTextView.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
         noteTextView.isEditable = false
         noteTextView.isScrollEnabled = false

         let maxWidth = min(currentFixedTextWidth * 0.8, 400)
         noteTextView.text = text
         let calculatedSize = noteTextView.sizeThatFits(CGSize(width: maxWidth, height: .greatestFiniteMagnitude))
         noteTextView.bounds = CGRect(origin: .zero, size: calculatedSize)

         guard let noteImage = renderViewToImage(noteTextView) else {
             print("VC Error: Failed to render note text view to image for ID \(noteID).")
             return
         }

         let noteImageView = UIImageView(image: noteImage)
         noteImageView.frame = CGRect(origin: position, size: calculatedSize)
         noteImageView.layer.shadowColor = UIColor.black.cgColor
         noteImageView.layer.shadowOpacity = 0.15
         noteImageView.layer.shadowOffset = CGSize(width: 0, height: 3)
         noteImageView.layer.shadowRadius = 5
         noteImageView.isUserInteractionEnabled = false

         if let firstTile = canvasTiles.first {
             container.insertSubview(noteImageView, belowSubview: firstTile)
         } else {
             container.addSubview(noteImageView)
             container.sendSubviewToBack(noteImageView)
             print("VC Warning: No drawing tiles found, added note image view to back.")
         }
         noteImageViews[noteID] = noteImageView
         print("VC: Added/Updated note image view for ID \(noteID) at \(noteImageView.frame.origin)")
     }

    func renderViewToImage(_ view: UIView) -> UIImage? {
        let renderer = UIGraphicsImageRenderer(bounds: view.bounds)
        guard Thread.isMainThread else {
            var image: UIImage?
            DispatchQueue.main.sync {
                image = renderer.image { context in
                    view.layer.render(in: context.cgContext)
                }
            }
            return image
        }
        return renderer.image { context in
            view.layer.render(in: context.cgContext)
        }
    }

    // MARK: - Note Interaction

    @objc func handleGlobalTap(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let tapLocationInView = gesture.location(in: view)
        guard let container = containerView, let scrollView = self.scrollView else { return }
        let tapLocationInContainer = view.convert(tapLocationInView, to: container)

        print("VC: Global tap detected at view coords: \(tapLocationInView), container coords: \(tapLocationInContainer)")

        if let tappedNoteID = findTappedNoteID(at: tapLocationInContainer) {
            handleNoteTap(noteID: tappedNoteID)
        } else {
            print("VC: Global tap did not hit any known note image view.")
            view.endEditing(true)
             if let picker = toolPicker, let activeCanvas = findActiveCanvas() {
                  if (!activeCanvas.isFirstResponder) { activeCanvas.becomeFirstResponder() }
                  picker.setVisible(true, forFirstResponder: activeCanvas)
             }
        }
    }

    func findTappedNoteID(at point: CGPoint) -> String? {
        guard let container = containerView else { return nil }
        for subview in container.subviews.reversed() {
            if let noteImageView = subview as? UIImageView {
                if let noteID = noteImageViews.first(where: { $0.value == noteImageView })?.key {
                    if noteImageView.frame.contains(point) {
                        print("VC: Tap hit note ID: \(noteID) at frame: \(noteImageView.frame)")
                        return noteID
                    }
                }
            }
        }
        return nil
    }

    func handleNoteTap(noteID: String) {
        print("VC: Handling tap on note ID: \(noteID)")
        guard let context = viewContext else { return }
        guard let noteUUID = UUID(uuidString: noteID) else {
             print("VC Error: Invalid UUID string for noteID: \(noteID)")
             return
        }
        guard let imageView = noteImageViews[noteID] else {
            print("VC Error: Could not find imageView for noteID: \(noteID)")
            return
        }

        var noteTextFromCoreData: String?
        context.performAndWait {
            let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteUUID as CVarArg)
            fetchRequest.fetchLimit = 1
            do {
                let results = try context.fetch(fetchRequest)
                noteTextFromCoreData = results.first?.text
            } catch {
                 print("VC Error: Failed to fetch note \(noteID) for tap action: \(error)")
            }
        }

        guard let noteText = noteTextFromCoreData else {
            print("VC Error: Could not find note data in Core Data for noteID: \(noteID)")
            deleteNote(noteID: noteID)
            return
        }

        let actionMenu = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        if let popoverController = actionMenu.popoverPresentationController {
            popoverController.sourceView = imageView
            popoverController.sourceRect = imageView.bounds
            popoverController.permittedArrowDirections = [.up, .down]
        }

        actionMenu.addAction(UIAlertAction(title: "Edit Note", style: .default, handler: { [weak self] _ in
             self?.requestEditNote(noteID: noteID, noteText: noteText)
        }))

        actionMenu.addAction(UIAlertAction(title: "Delete Note", style: .destructive, handler: { [weak self] _ in
            self?.deleteNote(noteID: noteID)
        }))

        actionMenu.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        DispatchQueue.main.async {
             self.present(actionMenu, animated: true)
        }
    }

    func requestEditNote(noteID: String, noteText: String) {
        guard !noteID.isEmpty else {
            print("VC Error: Cannot request edit for empty noteID")
            return
        }
        let userInfo: [String: Any] = [
            "noteID": noteID,
            "noteText": noteText,
            "bibleName": currentBibleName,
            "book": currentBook,
            "chapter": currentChapter
        ]
        print("VC: Requesting edit for note ID: \(noteID)")
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: Notification.Name.requestEditNote,
                object: nil,
                userInfo: userInfo
            )
            print("VC: Posted note edit request notification for ID: \(noteID)")
        }
    }

    func deleteNote(noteID: String) {
        guard let context = viewContext else { return }
        guard let noteUUID = UUID(uuidString: noteID) else {
             print("VC Error: Invalid UUID string for noteID: \(noteID)")
             return
        }

        DispatchQueue.main.async {
            if let noteImageView = self.noteImageViews.removeValue(forKey: noteID) {
                noteImageView.removeFromSuperview()
                print("VC: Removed note image view for ID: \(noteID)")
            }
        }

        context.perform {
            let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteUUID as CVarArg)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let noteToDelete = results.first {
                    context.delete(noteToDelete)
                    try context.save()
                    print("VC: Deleted note with ID: \(noteID) from Core Data")
                } else {
                     print("VC Warning: Note \(noteID) not found in Core Data for deletion.")
                }
            } catch {
                 print("VC Error: Failed to fetch or delete note \(noteID): \(error)")
            }
        }
    }

    // MARK: - Note Dragging Gesture Handling

    @objc func handleNoteLongPressDrag(_ gesture: UILongPressGestureRecognizer) {
        guard let container = containerView, let scrollView = self.scrollView else { return }
        let locationInContainer = gesture.location(in: container)

        switch gesture.state {
        case .began:
            print("VC Drag: Long press began at container coords: \(locationInContainer)")
            if let tappedNoteID = findTappedNoteID(at: locationInContainer) {
                if let noteImageView = noteImageViews[tappedNoteID] {
                    print("VC Drag: Began on note ID: \(tappedNoteID)")
                    isDraggingNote = true
                    draggedNoteID = tappedNoteID
                    draggedNoteImageView = noteImageView

                    let touchLocationInImageView = gesture.location(in: noteImageView)
                    dragInitialTouchOffset = CGPoint(x: touchLocationInImageView.x - noteImageView.bounds.midX,
                                                     y: touchLocationInImageView.y - noteImageView.bounds.midY)

                    container.bringSubviewToFront(noteImageView)
                    UIView.animate(withDuration: 0.2) {
                        noteImageView.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
                        noteImageView.alpha = 0.8
                    }
                    scrollView.isScrollEnabled = false
                    print("VC Drag: Disabled scroll view interaction.")
                } else {
                    print("VC Drag Error: Found note ID \(tappedNoteID) but no corresponding UIImageView in dictionary.")
                }
            } else {
                print("VC Drag: Long press did not start on a note.")
            }

        case .changed:
            if isDraggingNote, let draggedView = draggedNoteImageView {
                let newCenter = CGPoint(x: locationInContainer.x - dragInitialTouchOffset.x,
                                        y: locationInContainer.y - dragInitialTouchOffset.y)
                draggedView.center = newCenter
            }

        case .ended:
            if isDraggingNote, let draggedView = draggedNoteImageView, let noteID = draggedNoteID {
                print("VC Drag: Ended for note ID: \(noteID)")
                let finalFrameOrigin = draggedView.frame.origin
                let finalPosition = finalFrameOrigin

                print("VC Drag: Final frame origin (container coords): \(finalPosition)")

                updateNotePositionInCoreData(noteID: noteID, newPosition: finalPosition)

                UIView.animate(withDuration: 0.2) {
                    draggedView.transform = .identity
                    draggedView.alpha = 1.0
                }
                scrollView.isScrollEnabled = true
                print("VC Drag: Re-enabled scroll view interaction.")
                isDraggingNote = false
                draggedNoteID = nil
                draggedNoteImageView = nil
                dragInitialTouchOffset = .zero
            } else if isDraggingNote {
                 print("VC Drag: Ended with inconsistent state, cleaning up.")
                 scrollView.isScrollEnabled = true
                 isDraggingNote = false
                 draggedNoteID = nil
                 draggedNoteImageView?.transform = .identity
                 draggedNoteImageView?.alpha = 1.0
                 draggedNoteImageView = nil
                 dragInitialTouchOffset = .zero
            }

        case .cancelled, .failed:
            if isDraggingNote, let draggedView = draggedNoteImageView {
                print("VC Drag: Cancelled/Failed for note ID: \(draggedNoteID ?? "unknown")")
                UIView.animate(withDuration: 0.2) {
                    draggedView.transform = .identity
                    draggedView.alpha = 1.0
                }
                scrollView.isScrollEnabled = true
                print("VC Drag: Re-enabled scroll view interaction.")
                isDraggingNote = false
                draggedNoteID = nil
                draggedNoteImageView = nil
                dragInitialTouchOffset = .zero
            }

        default:
            break
        }
    }

    func updateNotePositionInCoreData(noteID: String, newPosition: CGPoint) {
        guard let context = viewContext else { return }
         guard let noteUUID = UUID(uuidString: noteID) else {
              print("VC Drag Error: Invalid UUID string for noteID: \(noteID)")
              return
         }

        context.perform {
            let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteUUID as CVarArg)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let noteToUpdate = results.first {
                    noteToUpdate.positionX = newPosition.x
                    noteToUpdate.positionY = newPosition.y
                    noteToUpdate.timestamp = Date()
                    try context.save()
                    print("VC Drag: Updated position for note ID \(noteID) to \(newPosition) in Core Data")
                } else {
                    print("VC Drag Error: Could not find note with ID \(noteID) in Core Data to save position.")
                }
            } catch {
                 print("VC Drag Error: Failed to fetch or save position for note \(noteID): \(error)")
            }
        }
    }
}