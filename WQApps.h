#import <UIKit/UIKit.h>

// Resolves and validates an installed app data container using the same
// LaunchServices path used by the Apps and Shortcuts features.
NSString *_Nullable wq_app_data_container_for_bundle_id(NSString *_Nonnull bundleID,
                                                         NSString *_Nullable *_Nullable error);

// Reapplies the pre-restore safety state after an interrupted restore.
// Call on the serial I/O queue before presenting the result to the user.
NSString *_Nullable wq_recover_interrupted_restore(void);

@interface WQAppsViewController : UITableViewController <UISearchResultsUpdating>
// Opens Apps and, once the list is read, offers to restore this app's backup
// (from the App Backups long-press menu).
- (nonnull instancetype)initRestoringBundleID:(nonnull NSString *)bundleID;
@end
