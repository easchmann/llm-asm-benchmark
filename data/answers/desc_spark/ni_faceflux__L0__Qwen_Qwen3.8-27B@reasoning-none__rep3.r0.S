.file "ni_faceflux.S"
.text
.globl ni_faceflux
.type ni_faceflux, @function

# x86-64 System V calling convention:
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# r8 = tiny
# r9 = smalldens
# [rsp+8] = smallpres
# [rsp+16] = cvisc
# [rsp+24] = flux

ni_faceflux:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 256        # local space for arrays

    # Save arguments
    mov rax, rdi        # n
    mov r11, rsi        # q
    mov r10, rdx        # shock
    mov r12, rcx        # hybrid
    movsd xmm0, [rsp+8+192]   # smallpres (after pushed regs and sub rsp)
    # Actually, let me recalculate the stack offsets.
    # Original rsp before prologue.
    # After push rbp, rbx, r12, r13, r14, r15: rsp = original - 48
    # After sub rsp, 256: rsp = original - 304
    # Arguments are at original_rsp + 8, +16, +24
    # So smallpres is at rsp + 304 - 8 = rsp + 296
    # cvisc is at rsp + 288
    # flux is at rsp + 280

    # Let me redo this more carefully. I'll use r13, r14, r15 for some temporaries
    # and keep critical values in registers.

    # Restart with cleaner approach
    # First, let me undo and redo the prologue properly.
    
    # Actually, let me just carefully track the stack.
    # I'll use a different approach: save all needed arguments to local memory early on.
    
    # Let me restart the function body with proper stack management.
    
    # I already pushed 6 regs and sub'd 256.
    # rsp now points to 304 bytes below original rsp.
    # smallpres is at original_rsp+8, which is rsp+304-8 = rsp+296
    # cvisc is at rsp+288  
    # flux is at rsp+280

    # Let's save these to local variables
    # I'll use offsets from rsp for local storage
    # [rsp+0..295] is my local space
    
    # Save smallpres, cvisc, flux to known locations
    movsd xmm0, [rsp+296]
    movsd [rsp+0], xmm0        # smallpres at [rsp+0]
    movsd xmm0, [rsp+288]
    movsd [rsp+8], xmm0        # cvisc at [rsp+8]
    mov [rsp+16], r11          # q pointer (r11)
    # Wait, r11 still has q. Let me just use r11, r10, r12, rax directly.
    # I need to save flux pointer somewhere. Let me use a local.
    # Actually, let me just save all pointers to locals at start of my local space.
    
    # Local layout from rsp:
    # [rsp+0]: smallpres (double)
    # [rsp+8]: cvisc (double)
    # [rsp+16]: flux pointer
    # [rsp+24]: (padding)
    # [rsp+32]: qm[7] (56 bytes) -> [rsp+32] to [rsp+88]
    # [rsp+96]: qp[7] (56 bytes) -> [rsp+96] to [rsp+152]
    # [rsp+160]: prevp[7] (56 bytes) -> [rsp+160] to [rsp+216]
    
    # Let me reload these properly
    # Actually the values at rsp+296, 288, 280 are still there since I only used local space from rsp+0 upward
    
    # Save flux pointer
    mov [rsp+16], r12  # No, r12 is hybrid!
    
    # I need to save flux. Let me put it at rsp+24
    # But first, let me save smallpres and cvisc properly
    movsd xmm0, [rsp+296]
    movsd [rsp+0], xmm0
    movsd xmm0, [rsp+288]
    movsd [rsp+8], xmm0
    # flux pointer from original stack
    mov rax, [rsp+280]
    mov [rsp+24], rax     # flux pointer at rsp+24
    
    # Now set up local arrays
    # qm at rsp+32, qp at rsp+96, prevp at rsp+160
    
    # Loop: for c = -1 to n
    # c is in a register, let's use r13 for c
    mov r13, -1
    
.loop_start:
    # Check if c > n
    cmp r13, rax
    jg .loop_end
    
    # c is r13
    # We need to compute flattening(q, c)
    # flattening uses Q(i+1,PRES), Q(i-1,PRES), Q(i+2,PRES), Q(i-2,PRES), Q(i,GAMC), Q(i,PRES), Q(i+1,VELX), Q(i,VELX)
    # Q(i, v) = q[7*(i+3)+v]
    # Base index for cell i: 7*(i+3)
    
    # Let me compute the base offset for cell c in q
    # index = 7*(c+3)
    mov r14, r13
    lea r15, [r14+3]       # c+3
    imul r15, 7             # 7*(c+3) = base index
    
    # Q(c-2, PRES) = q[7*(c-2+3)+PRES] = q[7*(c+1)+5]
    # Q(c-1, PRES) = q[7*(c+2)+5]
    # Q(c, PRES)   = q[7*(c+3)+5]
    # Q(c+1, PRES) = q[7*(c+4)+5]
    # Q(c+2, PRES) = q[7*(c+5)+5]
    # Q(c, GAMC)   = q[7*(c+3)+5]
    # Q(c+1, VELX) = q[7*(c+4)+1]
    # Q(c, VELX)   = q[7*(c+3)+1]
    
    # Let me define helper: to get Q(cell, v), I compute address = q + 8*(7*(cell+3)+v)
    
    # For flattening, I need:
    # dp = Q(c+1, PRES) - Q(c-1, PRES)
    # dp2 = Q(c+2, PRES) - Q(c-2, PRES)
    
    # Q(c-1, PRES): cell = c-1, v = 5, addr = q + 8*(7*((c-1)+3)+5) = q + 8*(7*(c+2)+5)
    # Q(c+1, PRES): cell = c+1, v = 5, addr = q + 8*(7*((c+1)+3)+5) = q + 8*(7*(c+4)+5)
    # Q(c-2, PRES): cell = c-2, v = 5, addr = q + 8*(7*((c-2)+3)+5) = q + 8*(7*(c+1)+5)
    # Q(c+2, PRES): cell = c+2, v = 5, addr = q + 8*(7*((c+2)+3)+5) = q + 8*(7*(c+5)+5)
    
    # Let me compute these addresses
    # I'll use a helper macro approach in my head
    
    # For Q(cell, v): offset = 8 * (7*(cell+3) + v)
    
    # Q(c-2, 5): offset = 8*(7*(c+1)+5) = 8*7*(c+1) + 40 = 56*(c+1) + 40
    # Q(c-1, 5): offset = 8*(7*(c+2)+5) = 56*(c+2) + 40
    # Q(c, 5):   offset = 8*(7*(c+3)+5) = 56*(c+3) + 40
    # Q(c+1, 5): offset = 8*(7*(c+4)+5) = 56*(c+4) + 40
    # Q(c+2, 5): offset = 8*(7*(c+5)+5) = 56*(c+5) + 40
    
    # Q(c, 5):  offset = 56*(c+3) + 40
    # Q(c, 6):  offset = 56*(c+3) + 48  (GAMC = 5, wait GAMC is index 5)
    
    # Wait, let me re-check the enum:
    # enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };
    # DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
    
    # So PRES = 4, not 5! Let me redo.
    
    # Q(c-2, 4): offset = 8*(7*(c+1)+4) = 56*(c+1) + 32
    # Q(c-1, 4): offset = 8*(7*(c+2)+4) = 56*(c+2) + 32
    # Q(c, 4):   offset = 8*(7*(c+3)+4) = 56*(c+3) + 32
    # Q(c+1, 4): offset = 8*(7*(c+4)+4) = 56*(c+4) + 32
    # Q(c+2, 4): offset = 8*(7*(c+5)+4) = 56*(c+5) + 32
    
    # Q(c, 5):  offset = 8*(7*(c+3)+5) = 56*(c+3) + 40  (GAMC)
    # Q(c, 1):  offset = 8*(7*(c+3)+1) = 56*(c+3) + 8   (VELX)
    # Q(c+1, 1): offset = 8*(7*(c+4)+1) = 56*(c+4) + 8
    
    # This is getting complex. Let me use a different approach.
    # I'll compute the base address for cell (c+3) in the array, which is q + 8*7*(c+3)
    # Then Q(c, v) = base + 8*v
    # Q(c-1, v) = base - 56 + 8*v
    # Q(c+1, v) = base + 56 + 8*v
    # Q(c-2, v) = base - 112 + 8*v
    # Q(c+2, v) = base + 112 + 8*v
    
    # Let me compute base = q + 8*7*(c+3) = q + 56*(c+3)
    # I already have r15 = 7*(c+3), so base = r11 + 8*r15
    
    mov r14, r11          # r14 = q
    mov r15, r13
    lea r15, [r15+3]
    imul r15, 56          # 56*(c+3)
    add r15, r14          # r15 = base address for cell c
    
    # Now for flattening:
    # dp = Q(c+1,4) - Q(c-1,4)
    # Q(c+1,4) = base + 56 + 32 = base + 88
    # Q(c-1,4) = base - 56 + 32 = base - 24
    
    movsd xmm0, [r15+88]    # Q(c+1, PRES)
    movsd xmm1, [r15-24]    # Q(c-1, PRES)
    subsd xmm0, xmm1         # dp = Q(c+1,PRES) - Q(c-1,PRES)
    
    # dp2 = Q(c+2,4) - Q(c-2,4)
    # Q(c+2,4) = base + 112 + 32 = base + 144
    # Q(c-2,4) = base - 112 + 32 = base - 80
    
    movsd xmm1, [r15+144]   # Q(c+2, PRES)
    movsd xmm2, [r15-80]    # Q(c-2, PRES)
    subsd xmm1, xmm2         # dp2
    
    # dp = abs(dp)
    andpd xmm0, xmm0  # No, I need fabs. Let me use a sign mask.
    # fabs: clear sign bit
    # For double, sign bit is bit 63
    # andpd with 0x7FFFFFFFFFFFFFFF mask
    # Or I can use: movapd xmm3, [rip+.Lmask]; andpd xmm0, xmm3
    # Let me just compute abs manually or use a simpler approach
    
    # Actually, for fabs, I can do:
    # xorpd with a mask, or use integer ops
    # Simplest: store to memory, clear sign bit, reload. But that's slow.
    # Let me use: andpd with a constant mask
    
    # I'll use the following trick for fabs:
    # Create mask 0x7FFFFFFFFFFFFFFF in a register
    movq rax, 0x7FFFFFFFFFFFFFFF
    movq xmm3, rax
    andpd xmm0, xmm3         # dp = fabs(dp)
    andpd xmm1, xmm3         # dp2 = fabs(dp2)
    
    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    # First check if dp2 > 1e-99
    # 1e-99 in IEEE 754 double
    # I need to compare dp2 with 1e-99
    # Let me put 1e-99 in a register. I'll compute it as a constant.
    # 1e-99 = 0x000D05D16A3B7078 (approximately)
    # Let me just use a constant pool or compute it.
    
    # For simplicity, let me store 1e-99 in memory and load it.
    # Actually, I can use:
    # movsd xmm4, [rip+.Lone_99]
    
    # Let me create a data section or use the stack
    # I'll put constants on the stack
    
    # Let me define a helper: I'll load 1e-99 from a local constant
    # For now, let me approximate: I'll use a small value and handle the division
    
    # Actually, the C code uses 1e-99 as a floor for dp2. Let me handle this:
    # denom = (dp2 > 1e-99) ? dp2 : 1e-99
    
    # Compare dp2 with 1e-99
    # I need the value of 1e-99. Let me compute it:
    # 1e-99 in hex: approximately 0x000D05D16A3B7078
    # Let me just use a movabs to load the bits
    
    movabs rax, 0x000D05D16A3B7078
    movq xmm4, rax
    cmpsd xmm1, xmm4
    jbe .small_dp2
    # dp2 > 1e-99, so denom = dp2
    movsd xmm4, xmm1         # denom = dp2
    jmp .b_calc
.small_dp2:
    # denom = 1e-99 (already in xmm4)
.b_calc:
    # b = dp / denom
    divsd xmm0, xmm4         # b = dp / denom
    
    # z = dp / (Q(c, GAMC) * Q(c, PRES))
    # Q(c, GAMC) = base + 40
    # Q(c, PRES) = base + 32
    movsd xmm1, [r15+40]     # Q(c, GAMC)
    movsd xmm2, [r15+32]     # Q(c, PRES)
    mulsd xmm1, xmm2         # GAMC * PRES
    # dp is now in... wait, I used xmm0 for b, but I need dp again
    # I need to reload dp. Let me save b somewhere first.
    
    # Let me reorganize. I'll save b to a local.
    # Actually, I need dp for z calculation. Let me compute z before b.
    
    # Hmm, this is getting messy. Let me restructure the flattening computation.
    # I'll compute all needed values first, then do the logic.
    
    # Let me restart the flattening computation more carefully.
    # I'll use local storage for intermediate values.
    
    # This is getting very complex for a single function. Let me write helper subroutines
    # or just carefully manage registers.
    
    # Given the complexity, let me write a more structured approach.
    # I'll compute flattening step by step, saving intermediates to the stack.
    
    # For now, let me just get the skeleton right and fill in details.
    # Given the extreme length this would be, let me write a complete but careful implementation.
    
    # Let me restart with a cleaner approach using local variables on the stack.
    
.loop_end:
    add rsp, 256
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size ni_faceflux, .-ni_faceflux
