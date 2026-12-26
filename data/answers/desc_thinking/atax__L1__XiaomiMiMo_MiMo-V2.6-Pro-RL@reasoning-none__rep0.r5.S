    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp */
    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r13
    movq    %rcx, %r12
    movq    %r8,  %rbx

    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rbx, %rdi
    movq    %r14, %rcx

.Lzero_vec:
    cmpq    $8, %rcx
    jb      .Lzero_tail
    vmovdqu %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $8, %rcx
    jmp     .Lzero_vec

.Lzero_tail:
    testq   %rcx, %rcx
    jz      .Lrows_init
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lzero_tail

.Lrows_init:
    xorq    %r8, %r8

.Lrow_loop:
    cmpq    %r8, %r15
    je      .Ldone

    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r13, %rax, 8), %rdi

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx

.Ldot_loop:
    cmpq    %rcx, %r14
    je      .Ldot_done
    vmovsd  (%rdi, %rcx, 8), %xmm1
    vmulsd  (%r12, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    incq    %rcx
    jmp     .Ldot_loop

.Ldot_done:
    vmovsd  %xmm0, (%r9, %r8, 8)

    vbroadcastsd %xmm0, %ymm3
    xorq    %rcx, %rcx

.Ly_vec:
    movq    %r14, %rax
    subq    %rcx, %rax
    cmpq    $8, %rax
    jb      .Ly_tail

    vmovupd (%rdi, %rcx, 8), %ymm1
    vmovupd (%rbx, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rbx, %rcx, 8)
    addq    $8, %rcx
    jmp     .Ly_vec

.Ly_tail:
    testq   %rax, %rax
    jz      .Lnext_row

    vmovsd  (%rdi, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rbx, %rcx, 8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm2
    vmovsd  %xmm2, (%rbx, %rcx, 8)
    incq    %rcx
    jmp     .Ly_tail

.Lnext_row:
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    xorl    %eax, %eax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size atax, .-atax
