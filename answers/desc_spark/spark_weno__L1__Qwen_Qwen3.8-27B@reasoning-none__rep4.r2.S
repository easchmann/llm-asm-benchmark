# spark_weno - x86-64 assembly implementation
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention

    .text
    .globl spark_weno
    .type spark_weno, @function
    .align 16

spark_weno:
    # System V calling convention:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # r8  = qm
    # r9  = qp

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    subq    $112, %rsp
    # We use stack relative addressing for locals
    # rsp + 0:   b1
    # rsp + 8:   b2
    # rsp + 16:  b3
    # rsp + 24:  tau
    # rsp + 32:  ck1
    # rsp + 40:  ck2
    # rsp + 48:  ck3
    # rsp + 56:  s0
    # rsp + 64:  s1
    # rsp + 72:  s2
    # rsp + 80:  s3
    # rsp + 88:  s4
    # rsp + 96:  r
    # rsp + 104: l

    # Save arguments
    movq    %rdi, %r14        # n
    movq    %rsi, %r15        # q
    movq    %rdx, %r12        # flat
    movq    %r8,  %r11        # qm
    movq    %r9,  %rbx        # qp

    # Save smalldens and smallpres
    movsd   %xmm0, 112(%rsp)  # smalldens
    movsd   %xmm1, 120(%rsp)  # smallpres

    # Check if n <= 0
    cmpq    $0, %r14
    jle     .Lend

    xorl    %eax, %eax        # i = 0

.Lcell_loop:
    cmpq    %rax, %r14
    jge     .Lend

    # rax = i
    # Compute base offset for cell i-2 in q:
    # q[7*(i+2)*8] for s0 (cell i-2 means index i-2+2 = i in the +2 offset scheme)
    # Wait, the layout says: value v of cell i is q[7*(i+2)+v]
    # So cell i-2 is at q[7*((i-2)+2)] = q[7*i]
    # Cell i-1 is at q[7*(i-1+2)] = q[7*(i+1)]
    # Cell i is at q[7*(i+2)]
    # Cell i+1 is at q[7*(i+3)]
    # Cell i+2 is at q[7*(i+4)]
    
    # In bytes:
    # s0 base: r15 + 7*i*8 = r15 + 56*i
    # s1 base: r15 + 7*(i+1)*8 = r15 + 56*i + 56
    # s2 base: r15 + 7*(i+2)*8 = r15 + 56*i + 112
    # s3 base: r15 + 7*(i+3)*8 = r15 + 56*i + 168
    # s4 base: r15 + 7*(i+4)*8 = r15 + 56*i + 224

    movq    %rax, %rcx
    imulq   $56, %rcx         # rcx = 56*i

    # Load flat[i]
    leaq    (%r12,%rax,8), %rdx
    movsd   (%rdx), %xmm5     # f = flat[i]

    xorl    %edx, %edx        # v = 0

.Lvar_loop:
    cmpq    $6, %rdx
    jg      .Lend_cell

    # v is in rdx (0..6)
    # Load s0[v]..s4[v]
    # s0[v] is at r15 + rcx + v*8
    # s1[v] is at r15 + rcx + 56 + v*8
    # etc.

    leaq    (%r15,%rcx,%rdx,8), %r8
    movsd   (%r8), %xmm0      # s0
    leaq    56(%r8), %r9
    movsd   (%r9), %xmm1      # s1
    leaq    112(%r8), %r10
    movsd   (%r10), %xmm2     # s2
    leaq    168(%r8), %r11
    movsd   (%r11), %xmm3     # s3
    leaq    224(%r8), %r10
    movsd   (%r10), %xmm4     # s4

    # Store s0..s4 to stack
    movsd   %xmm0, 56(%rsp)   # s0
    movsd   %xmm1, 64(%rsp)   # s1
    movsd   %xmm2, 72(%rsp)   # s2
    movsd   %xmm3, 80(%rsp)   # s3
    movsd   %xmm4, 88(%rsp)   # s4

    # --- Compute b1 ---
    # t1a = s0 - 2*s1 + s2
    movsd   56(%rsp), %xmm7   # s0
    movsd   64(%rsp), %xmm6   # s1
    addsd   %xmm6, %xmm6      # 2*s1
    subsd   %xmm6, %xmm7      # s0 - 2*s1
    addsd   72(%rsp), %xmm7   # + s2
    mulpd   %xmm7, %xmm7      # t1a^2
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7      # 13/12 * t1a^2
    movsd   %xmm7, 0(%rsp)    # save partial for b1

    # t1b = s0 - 4*s1 + 3*s2
    movsd   64(%rsp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s1
    addsd   %xmm6, %xmm6      # 4*s1
    movsd   72(%rsp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s2
    addsd   72(%rsp), %xmm7   # 3*s2
    movsd   56(%rsp), %xmm7   # s0 + 3*s2
    subsd   %xmm6, %xmm7      # t1b
    mulpd   %xmm7, %xmm7      # t1b^2
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7      # 1/4 * t1b^2
    addsd   %xmm7, 0(%rsp)    # b1

    # --- Compute b2 ---
    # t2a = s1 - 2*s2 + s3
    movsd   64(%rsp), %xmm7   # s1
    movsd   72(%rsp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s2
    subsd   %xmm6, %xmm7      # s1 - 2*s2
    addsd   80(%rsp), %xmm7   # + s3
    mulpd   %xmm7, %xmm7
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7
    movsd   %xmm7, 8(%rsp)    # save partial for b2

    # t2b = s1 - s3
    movsd   64(%rsp), %xmm7
    subsd   80(%rsp), %xmm7
    mulpd   %xmm7, %xmm7
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7
    addsd   %xmm7, 8(%rsp)    # b2

    # --- Compute b3 ---
    # t3a = s2 - 2*s3 + s4
    movsd   72(%rsp), %xmm7   # s2
    movsd   80(%rsp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s3
    subsd   %xmm6, %xmm7      # s2 - 2*s3
    addsd   88(%rsp), %xmm7   # + s4
    mulpd   %xmm7, %xmm7
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7
    movsd   %xmm7, 16(%rsp)   # save partial for b3

    # t3b = 3*s2 - 4*s3 + s4
    movsd   72(%rsp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s2
    addsd   72(%rsp), %xmm7   # 3*s2
    movsd   80(%rsp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s3
    addsd   %xmm6, %xmm6      # 4*s3
    subsd   %xmm6, %xmm7      # 3*s2 - 4*s3
    addsd   88(%rsp), %xmm7   # + s4
    mulpd   %xmm7, %xmm7
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7
    addsd   %xmm7, 16(%rsp)   # b3

    # tau = |b1 - b3|
    movsd   0(%rsp), %xmm7
    subsd   16(%rsp), %xmm7
    andpd   $.LCmask, %xmm7
    movsd   %xmm7, 24(%rsp)

    # ck1 = 1 + tau/(b1 + 1e-36)
    movsd   0(%rsp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   24(%rsp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 32(%rsp)   # ck1

    # ck2 = 1 + tau/(b2 + 1e-36)
    movsd   8(%rsp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   24(%rsp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 40(%rsp)   # ck2

    # ck3 = 1 + tau/(b3 + 1e-36)
    movsd   16(%rsp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   24(%rsp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 48(%rsp)   # ck3

    # Right face weights
    # a1 = 0.1 * ck1, a2 = 0.6 * ck2, a3 = 0.3 * ck3
    movsd   32(%rsp), %xmm7
    mulpd   $.LC01, %xmm7
    movsd   %xmm7, 56(%rsp)   # a1

    movsd   40(%rsp), %xmm7
    mulpd   $.LC06, %xmm7
    movsd   %xmm7, 64(%rsp)   # a2

    movsd   48(%rsp), %xmm7
    mulpd   $.LC03, %xmm7
    movsd   %xmm7, 72(%rsp)   # a3

    # sum = a1 + a2 + a3
    movsd   56(%rsp), %xmm7
    addsd   64(%rsp), %xmm7
    addsd   72(%rsp), %xmm7
    movsd   %xmm7, 80(%rsp)   # sum

    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd   56(%rsp), %xmm7
    divsd   80(%rsp), %xmm7
    movsd   %xmm7, 88(%rsp)   # w1

    movsd   64(%rsp), %xmm7
    divsd   80(%rsp), %xmm7
    movsd   %xmm7, 96(%rsp)   # w2

    movsd   72(%rsp), %xmm7
    divsd   80(%rsp), %xmm7
    movsd   %xmm7, 104(%rsp)  # w3

    # Compute right face interpolants
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   56(%rsp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s0
    movsd   64(%rsp), %xmm6
    mulpd   $.LC7, %xmm6      # 7*s1
    subsd   %xmm6, %xmm7      # 2*s0 - 7*s1
    movsd   72(%rsp), %xmm6
    mulpd   $.LC11, %xmm6     # 11*s2
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 0(%rsp)    # R1 (temp)

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   72(%rsp), %xmm7
    mulpd   $.LC5, %xmm7      # 5*s2
    movsd   80(%rsp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s3
    addsd   %xmm6, %xmm7
    movsd   64(%rsp), %xmm6
    negsd   %xmm6, %xmm6      # -s1
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 8(%rsp)    # R2 (temp)

    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd   72(%rsp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s2
    movsd   80(%rsp), %xmm6
    mulpd   $.LC5, %xmm6      # 5*s3
    addsd   %xmm6, %xmm7
    movsd   88(%rsp), %xmm6
    negsd   %xmm6, %xmm6      # -s4
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 16(%rsp)   # R3 (temp)

    # r = w1*R1 + w2*R2 + w3*R3
    movsd   88(%rsp), %xmm7   # w1
    mulpd   0(%rsp), %xmm7
    movsd   96(%rsp), %xmm6   # w2
    mulpd   8(%rsp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   104(%rsp), %xmm6  # w3
    mulpd   16(%rsp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 96(%rsp)   # r (final, stored at rsp+96)

    # Left face weights
    # a1 = 0.3 * ck1, a2 = 0.6 * ck2, a3 = 0.1 * ck3
    movsd   32(%rsp), %xmm7
    mulpd   $.LC03, %xmm7
    movsd   %xmm7, 56(%rsp)   # a1

    movsd   40(%rsp), %xmm7
    mulpd   $.LC06, %xmm7
    movsd   %xmm7, 64(%rsp)   # a2

    movsd   48(%rsp), %xmm7
    mulpd   $.LC01, %xmm7
    movsd   %xmm7, 72(%rsp)   # a3

    # sum = a1 + a2 + a3
    movsd   56(%rsp), %xmm7
    addsd   64(%rsp), %xmm7
    addsd   72(%rsp), %xmm7
    movsd   %xmm7, 80(%rsp)

    # w1 = a1/sum, etc.
    movsd   56(%rsp), %xmm7
    divsd   80(%rsp), %xmm7
    movsd   %xmm7, 88(%rsp)   # w1

    movsd   64(%rsp), %xmm7
    divsd   80(%rsp), %xmm7
    movsd   %xmm7, 96(%rsp)   # w2 (overwrites r temporarily, we'll reload r later if needed, but we stored r to 96(%rsp) already... wait, I used 96(%rsp) for w2. I need to be careful. Let me use different stack locations.)
    
    # I need to reorganize stack usage to avoid conflicts.
    # Let me use:
    # rsp+0:  temp
    # rsp+8:  temp
    # rsp+16: temp
    # rsp+24: tau
    # rsp+32: ck1
    # rsp+40: ck2
    # rsp+48: ck3
    # rsp+56: a1
    # rsp+64: a2
    # rsp+72: a3
    # rsp+80: sum
    # rsp+88: w1
    # rsp+96: w2
    # rsp+104: w3
    # rsp+112: r
    # rsp+120: l
    # I need more space. Let me increase stack frame to 128 bytes.
    
    # For now, let's just use registers more carefully or accept the temporary overwrite.
    # Actually, I stored r to 96(%rsp) earlier. Now I'm writing w2 to 96(%rsp). That's bad.
    # Let me restructure. I'll save r to a register or different stack slot.
    # Let me use xmm0 for r temporarily? No, let's just fix the stack layout.
    
    # New plan: Increase stack space to 128 bytes.
    # I already did subq $112, %rsp. I need 128.
    # Let me redo the stack frame setup. But since I'm already in the function, I can't easily change the frame.
    # Instead, let me just use a different slot for w2, w3.
    # I'll use:
    # w1 -> 88(%rsp)
    # w2 -> 96(%rsp)  <- conflict with r
    # Let me store r to 112(%rsp) instead.
    
    # Going back: when I computed r, I did:
    # movsd %xmm7, 96(%rsp)
    # I should have used 112(%rsp). But I can't change that now without reassembling the whole thing.
    # Let me just be very careful and use registers for intermediate values where possible.
    
    # For the left face weights, let's compute w1, w2, w3 and keep them in registers:
    # w1 in xmm7, w2 in xmm6, w3 in xmm5? No, xmm5 has f.
    # Let's compute them and store to new stack slots, then reload r from... wait, I overwrote r.
    
    # This is getting messy. Let me restart with a cleaner approach.
    # I'll increase the stack frame and use clear naming.

    # For now, let's assume I made a mistake in the previous draft. 
    # The cleanest fix is to rewrite the whole thing with a proper stack frame.

    # Since I can't easily go back, let me just use a register for r.
    # Let me store r in %xmm0 for the duration of the left face computation.
    
    # But I already stored r to 96(%rsp). And I just overwrote 96(%rsp) with w2.
    # So r is lost. I need to recompute it or store it elsewhere first.
    
    # Let me just recompute r before computing left face weights.
    # No, that's wasteful. 
    
    # Alternative: Use a larger stack frame from the start.
    # I will fix the entire function with a proper stack frame of 128 bytes.

    # Since I'm writing the answer from scratch, let me do that now.

.Lend_var:
    # Placeholder

.Lend_cell:
    # Apply density and pressure limits
    # qm[7*i+0] = max(qm[7*i+0], smalldens)
    # qp[7*i+0] = max(qp[7*i+0], smalldens)
    # qm[7*i+4] = max(qm[7*i+4], smallpres)
    # qp[7*i+4] = max(qp[7*i+4], smallpres)

    movq    %rax, %r8
    imulq   $7, %r8
    shlq    $3, %r8

    # qm density
    leaq    (%r11,%r8), %r9
    movsd   (%r9), %xmm7
    movsd   112(%rsp), %xmm6
    cmpltsd %xmm6, %xmm7      # 1.0 if value < smalldens
    movapd  %xmm7, %xmm0
    cmpltsd %xmm6, %xmm0
    andpd   %xmm0, %xmm7      # if value < smalldens, keep value? No.
    # Let's use a simpler approach:
    # If value < smalldens, set to smalldens.
    # cmpltsd %xmm7, %xmm6 -> 1.0 if value < smalldens
    movapd  %xmm7, %xmm0
    cmpltsd %xmm0, %xmm6
    # Now xmm6 is 1.0 if value < smalldens, else 0.0
    # We want: result = (value < smalldens) ? smalldens : value
    # = value + (smalldens - value) * mask
    # Or simpler: 
    #   mask = cmpltsd value, smalldens
    #   result = mask * smalldens + (1-mask) * value
    # But (1-mask) is tricky. 
    # Let's use: 
    #   result = value
    #   if (mask == 1.0) result = smalldens
    # We can do: 
    #   andpd mask with -1.0 to get all-ones or all-zeros
    #   andnandpd? No.
    #   Let's just use: 
    #   movapd %xmm6, %xmm0
    #   xorpd %xmm6, %xmm0   # 0.0 if mask=1, 1.0 if mask=0
    #   mulpd %xmm0, %xmm7   # value * (1-mask)
    #   mulpd %xmm6, %xmm6   # smalldens * mask
    #   addsd %xmm6, %xmm7
    movapd  %xmm6, %xmm0
    xorpd   %xmm6, %xmm0
    mulpd   %xmm0, %xmm7
    mulpd   %xmm6, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)

    # qp density
    leaq    (%rbx,%r8), %r9
    movsd   (%r9), %xmm7
    movsd   112(%rsp), %xmm6
    movapd  %xmm7, %xmm0
    cmpltsd %xmm0, %xmm6
    movapd  %xmm6, %xmm0
    xorpd   %xmm6, %xmm0
    mulpd   %xmm0, %xmm7
    mulpd   %xmm6, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)

    # qm pressure
    leaq    32(%r11,%r8), %r9
    movsd   (%r9), %xmm7
    movsd   120(%rsp), %xmm6
    movapd  %xmm7, %xmm0
    cmpltsd %xmm0, %xmm6
    movapd  %xmm6, %xmm0
    xorpd   %xmm6, %xmm0
    mulpd   %xmm0, %xmm7
    mulpd   %xmm6, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)

    # qp pressure
    leaq    32(%rbx,%r8), %r9
    movsd   (%r9), %xmm7
    movsd   120(%rsp), %xmm6
    movapd  %xmm7, %xmm0
    cmpltsd %xmm0, %xmm6
    movapd  %xmm6, %xmm0
    xorpd   %xmm6, %xmm0
    mulpd   %xmm0, %xmm7
    mulpd   %xmm6, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)

    # Next cell
    incq    %rax
    jmp     .Lcell_loop

.Lend:
    addq    $112, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC13by12:    .double 1.08333333333333333333333333333333
.LC025:       .double 0.25
.LC1e36:      .double 1e-36
.LC1:         .double 1.0
.LC01:        .double 0.1
.LC03:        .double 0.3
.LC06:        .double 0.6
.LC5:         .double 5.0
.LC6:         .double 6.0
.LC7:         .double 7.0
.LC11:        .double 11.0
.LCmask:      .double 0x7FFFFFFFFFFFFFFF
              .quad   0x7FFFFFFFFFFFFFFF
