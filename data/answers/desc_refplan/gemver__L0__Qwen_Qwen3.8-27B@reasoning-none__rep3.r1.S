.text
.globl gemver

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    64(%rsp), %r10
    movq    72(%rsp), %r11
    movq    80(%rsp), %rbx
    movq    88(%rsp), %r12
    movq    %rdi, %r13

    # Step 1
    xorl    %r14d, %r14d
.Ls1_row:
    cmpq    %r13, %r14
    jge     .Ls1_done
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax,8), %r15
    movsd   (,%rdx,8), %xmm3
    movsd   (,%r8,8),  %xmm4
    vpermilpd $0, %xmm3, %xmm3
    vpermilpd $0, %xmm4, %xmm4
    vmovdqu %xmm3, %ymm5
    vmovdqu %xmm4, %ymm6
    movq    %r13, %rax
    andq    $-4, %rax
    xorl    %r14d, %r14d
.Ls1_vec:
    cmpq    %rax, %r14
    jge     .Ls1_scalar
    vmovupd (%rcx,%r14,8), %ymm7
    vmovupd (%r9,%r14,8),  %ymm2
    vmulpd  %ymm7, %ymm5, %ymm3
    vmulpd  %ymm2, %ymm6, %ymm4
    vmovupd (%r15,%r14,8), %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r14,8)
    addq    $4, %r14
    jmp     .Ls1_vec
.Ls1_scalar:
.Ls1_scalar_loop:
    cmpq    %r13, %r14
    jge     .Ls1_next
    movsd   (%rcx,%r14,8), %xmm3
    movsd   (%r9,%r14,8),  %xmm4
    movsd   (,%rdx,8), %xmm5
    movsd   (,%r8,8),  %xmm6
    vmulsd  %xmm3, %xmm5, %xmm3
    vmulsd  %xmm4, %xmm6, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r15,%r14,8), %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    addq    $1, %r14
    jmp     .Ls1_scalar_loop
.Ls1_next:
    addq    $1, %r14
    jmp     .Ls1_row
.Ls1_done:

    # Step 2
    xorl    %r14d, %r14d
.Ls2_row:
    cmpq    %r13, %r14
    jge     .Ls2_done
    movq    %r14, %rax
    movsd   (%rbx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm3
    vpermilpd $0, %xmm3, %xmm3
    vmovdqu %xmm3, %ymm5
    imulq   %r13, %rax
    leaq    (%rsi,%rax,8), %r15
    movq    %r13, %rax
    andq    $-4, %rax
    xorl    %r14d, %r14d
.Ls2_vec:
    cmpq    %rax, %r14
    jge     .Ls2_scalar
    vmovupd (%r15,%r14,8), %ymm7
    vmovupd (%r11,%r14,8), %ymm0
    vmulpd  %ymm7, %ymm5, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .Ls2_vec
.Ls2_scalar:
.Ls2_scalar_loop:
    cmpq    %r13, %r14
    jge     .Ls2_next
    movsd   (%r15,%r14,8), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm5
    movsd   (%r11,%r14,8), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%r14,8)
    addq    $1, %r14
    jmp     .Ls2_scalar_loop
.Ls2_next:
    addq    $1, %r14
    jmp     .Ls2_row
.Ls2_done:

    # Step 3
    xorl    %r14d, %r14d
    movq    %r13, %rax
    andq    $-4, %rax
.Ls3_vec:
    cmpq    %rax, %r14
    jge     .Ls3_scalar
    vmovupd (%r11,%r14,8), %ymm0
    vmovupd (%r12,%r14,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .Ls3_vec
.Ls3_scalar:
.Ls3_scalar_loop:
    cmpq    %r13, %r14
    jge     .Ls3_done
    movsd   (%r11,%r14,8), %xmm0
    movsd   (%r12,%r14,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r14,8)
    addq    $1, %r14
    jmp     .Ls3_scalar_loop
.Ls3_done:

    # Step 4: use r12 for row index (z no longer needed)
    xorl    %r12d, %r12d
.Ls4_row:
    cmpq    %r13, %r12
    jge     .Ls4_done
    movq    %r12, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax,8), %r15
    xorpd   %xmm3, %xmm3
    xorl    %r14d, %r14d
    movq    %r13, %rax
    andq    $-4, %rax
.Ls4_vec:
    cmpq    %rax, %r14
    jge     .Ls4_scalar
    vmovupd (%r15,%r14,8), %ymm5
    vmovupd (%r11,%r14,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vextractf128 $0, %ymm5, %xmm5
    vextractf128 $1, %ymm5, %xmm6
    vpermilpd $0x31, %xmm5, %xmm5
    vaddpd   %xmm5, %xmm5, %xmm5
    vpermilpd $0x31, %xmm6, %xmm6
    vaddpd   %xmm6, %xmm6, %xmm6
    vaddpd   %xmm6, %xmm5, %xmm5
    vaddsd   %xmm5, %xmm3, %xmm3
    addq    $4, %r14
    jmp     .Ls4_vec
.Ls4_scalar:
.Ls4_scalar_loop:
    cmpq    %r13, %r14
    jge     .Ls4_fin
    movsd   (%r15,%r14,8), %xmm5
    movsd   (%r11,%r14,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    addq    $1, %r14
    jmp     .Ls4_scalar_loop
.Ls4_fin:
    vmulsd  %xmm3, %xmm0, %xmm5
    movsd   (%r10,%r12,8), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r12,8)
    addq    $1, %r12
    jmp     .Ls4_row
.Ls4_done:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
