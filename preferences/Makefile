include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = ShyPageDots17
ShyPageDots17_FILES = SPD17RootListController.m
ShyPageDots17_INSTALL_PATH = /Library/PreferenceBundles
ShyPageDots17_FRAMEWORKS = UIKit
ShyPageDots17_PRIVATE_FRAMEWORKS = Preferences
ShyPageDots17_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/ShyPageDots17.plist$(ECHO_END)
