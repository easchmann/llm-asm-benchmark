    .macro PRODUCT p, r, q, x, y, z
    movq    \x, %r13
    movq    \y, %r14
    movq    \z, %r12
    movq    \p, %rbx
    movq    \q, %r10
    andq    $-4, %r10
    leaq    (,\q,8), %r11

.Lrow\@:
    testq   %rbx, %rbx
    jle     .Lproduct_done\@

    /* Clear the current output row. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lzero_vector\@:
    cmpq    %r10, %rax
    jae     .Lzero_scalar\@
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vector\@
.Lzero_scalar\@:
    cmpq    \q, %rax
    jae     .Lzero_done\@
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar\@

.Lzero_done\@:
    xorl    %ebp, %ebp
    movq    %r12, %r15

.Lk_test\@:
    cmpq    \r, %rbp
    jae     .Lrow_done\@

    vbroadcastsd (%r14), %ymm0
    addq    $8, %r14
    xorl    %eax, %eax

.Lvector_loop\@:
    cmpq    %r10, %rax
    jae     .Lscalar_loop\@
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lvector_loop\@

.Lscalar_loop\@:
    cmpq    \q, %rax
    jae     .Lk_done\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lscalar_loop\@

.Lk_done\@:
    addq    %r11, %r15
    incq    %rbp
    jmp     .Lk_test\@

.Lrow_done\@:
    addq    %r11, %r13
    decq    %rbx
    jmp     .Lrow\@

.Lproduct_done\@:
    .endm

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* E = A * B: ni x nk times nk x nj. */
    PRODUCT %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D: nj x nm times nm x nl. */
    PRODUCT %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F: ni x nj times nj x nl. */
    PRODUCT %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
