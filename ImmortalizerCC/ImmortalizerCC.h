/* 
    Copyright (C) 2024  Serge Alagon

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program.  If not, see <https://www.gnu.org/licenses/>. 
*/

#import <UIKit/UIKit.h>
#import <ControlCenterUIKit/CCUIToggleModule.h>
#if __has_include(<ControlCenterUIKit/CCUIMenuModuleViewController.h>)
#import <ControlCenterUIKit/CCUIMenuModuleViewController.h>
#else
// The pinned SDK exports these classes but the RootHide headers lack their declarations.
#import <ControlCenterUIKit/CCUIContentModuleContentViewController-Protocol.h>
@interface CCUIButtonModuleViewController : UIViewController <CCUIContentModuleContentViewController>
@property(nonatomic, strong) UIImage *glyphImage;
@property(nonatomic, strong) UIImage *selectedGlyphImage;
@property(nonatomic, strong) UIColor *selectedGlyphColor;
@property(nonatomic, getter=isSelected) BOOL selected;
@end
@interface CCUIMenuModuleViewController : CCUIButtonModuleViewController
- (void)addActionWithTitle:(NSString *)title subtitle:(NSString *)subtitle glyph:(UIImage *)glyph handler:(void (^)(void))handler;
- (void)removeAllActions;
@end
#endif

@interface ImmortalizerCC : CCUIToggleModule
@property (nonatomic, assign) BOOL expandOnTap;
@end


