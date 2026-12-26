.globl mm3
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Now stack arguments are at 56(%rsp) through 96(%rsp)

    # Save stack arguments into callee-saved registers
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %rbp    # F
    movq    80(%rsp), %r12    # C
    movq    88(%rsp), %r13    # D
    movq    96(%rsp), %r14    # G

    # Store them in callee-saved registers for the whole function
    # r10 = A, r11 = B, rbp = F, r12 = C, r13 = D, r14 = G
    
    # Save them again to known positions relative to rsp - but let's just use the registers directly
    # We need to preserve them across the loops. Use callee-saved: rbp, r12, r13, r14.
    # Keep A in r15, B in rbx, but we need those for loops. Let's use different approach.
    
    # Actually, let's keep them on the stack explicitly before doing anything else
    subq    $48, %rsp
    movq    %r10, 40(%rsp)    # A
    movq    %r11, 32(%rsp)    # B
    movq    %rbp, 24(%rsp)    # F
    movq    %r12, 16(%rsp)    # C
    movq    %r13, 8(%rsp)     # D
    movq    %r14, 0(%rsp)     # G

    # Now stack layout: 
    # 0(%rsp): G, 8(%rsp): D, 16(%rsp): C, 24(%rsp): F, 32(%rsp): B, 40(%rsp): A
    # Original args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    #------------------------------------------------------------
    # 1) E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # p=ni, r=nk, q=nj
    #------------------------------------------------------------
    movq    %rdi, %r15        # p = ni
    movq    %rdx, %r14        # r = nk
    movq    %rsi, %r13        # q = nj
    movq    %r9, %r12         # E pointer

    xorl    %ebx, %ebx        # i = 0
.L1_row:
    cmpq    %r15, %rbx
    jge     .L1_done

    # Xrow = E + i*q*8
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r10   # Xrow

    # Yrow = A + i*r*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    40(%rsp), %r11    # A
    leaq    (%r11,%rax,8), %r11   # Yrow

    # Zero row X
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L1_zero_tail
    xorl    %edx, %edx
.L1_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L1_zero_vec
.L1_zero_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L1_zero_done
.L1_zero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L1_zero_scalar
.L1_zero_done:

    # k loop
    xorl    %ebp, %ebp
.L1_k:
    cmpq    %r14, %rbp
    jge     .L1_next

    vbroadcastsd (%r11,%rbp,8), %ymm0

    # Zrow = B + k*q*8
    movq    %r13, %rax
    imulq   %rbp, %rax
    movq    32(%rsp), %rcx    # B
    leaq    (%rcx,%rax,8), %rsi

    # vector part
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L1_tail
    xorl    %edx, %edx
.L1_vec:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L1_vec
.L1_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L1_k_inc
.L1_scalar:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L1_scalar
.L1_k_inc:
    incq    %rbp
    jmp     .L1_k

.L1_next:
    incq    %rbx
    jmp     .L1_row
.L1_done:

    #------------------------------------------------------------
    # 2) F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    # p=nj, r=nm, q=nl
    #------------------------------------------------------------
    movq    %rsi, %r15        # p = nj
    movq    %r8, %r14         # r = nm
    movq    %rcx, %r13        # q = nl
    movq    24(%rsp), %r12    # F

    xorl    %ebx, %ebx
.L2_row:
    cmpq    %r15, %rbx
    jge     .L2_done

    # Xrow = F + i*q*8
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r10

    # Yrow = C + i*r*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    16(%rsp), %r11    # C
    leaq    (%r11,%rax,8), %r11

    # Zero row X
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L2_zero_tail
    xorl    %edx, %edx
.L2_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L2_zero_vec
.L2_zero_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L2_zero_done
.L2_zero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L2_zero_scalar
.L2_zero_done:

    # k loop
    xorl    %ebp, %ebp
.L2_k:
    cmpq    %r14, %rbp
    jge     .L2_next

    vbroadcastsd (%r11,%rbp,8), %ymm0

    # Zrow = D + k*q*8
    movq    %r13, %rax
    imulq   %rbp, %rax
    movq    8(%rsp), %rcx     # D
    leaq    (%rcx,%rax,8), %rsi

    # vector
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L2_tail
    xorl    %edx, %edx
.L2_vec:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L2_vec
.L2_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L2_k_inc
.L2_scalar:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L2_scalar
.L2_k_inc:
    incq    %rbp
    jmp     .L2_k

.L2_next:
    incq    %rbx
    jmp     .L2_row
.L2_done:

    #------------------------------------------------------------
    # 3) G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    # p=ni, r=nj, q=nl
    #------------------------------------------------------------
    movq    %rdi, %r15        # p = ni
    movq    %rsi, %r14        # r = nj
    movq    %rcx, %r13        # q = nl
    movq    0(%rsp), %r12     # G

    xorl    %ebx, %ebx
.L3_row:
    cmpq    %r15, %rbx
    jge     .L3_done

    # Xrow = G + i*q*8
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r10

    # Yrow = E + i*r*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    %r9, %r11         # E
    leaq    (%r11,%rax,8), %r11

    # Zero row X
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L3_zero_tail
    xorl    %edx, %edx
.L3_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L3_zero_vec
.L3_zero_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L3_zero_done
.L3_zero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L3_zero_scalar
.L3_zero_done:

    # k loop
    xorl    %ebp, %ebp
.L3_k:
    cmpq    %r14, %rbp
    jge     .L3_next

    vbroadcastsd (%r11,%rbp,8), %ymm0

    # Zrow = F + k*q*8
    movq    %r13, %rax
    imulq   %rbp, %rax
    movq    24(%rsp), %rcx    # F
    leaq    (%rcx,%rax,8), %rsi

    # vector
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L3_tail
    xorl    %edx, %edx
.L3_vec:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L3_vec
.L3_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L3_k_inc
.L3_scalar:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L3_scalar
.L3_k_inc:
    incq    %rbp
    jmp     .L3_k

.L3_next:
    incq    %rbx
    jmp     .L3_row
.L3_done:

    # Cleanup
    addq    $48, %rsp         # remove the 6 saved pointers
    vzeroupper
    # pop callee-saved in reverse order
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
