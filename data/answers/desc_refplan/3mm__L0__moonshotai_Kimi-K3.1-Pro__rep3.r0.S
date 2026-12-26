    .text
    .globl mm3
    .type mm3, @function

/*
 * Compute X = Y * Z, where X is p x q, Y is p x r, and Z is r x q.
 *
 * PREG, QREG, RREG hold p, q, r.  XBASE, YBASE, ZBASE are registers or
 * stack memory operands containing the three matrix base addresses.
 */
.macro MM3_PRODUCT PREG, QREG, RREG, XBASE, YBASE, ZBASE
    movq    \XBASE, %r13            /* Current row of X */
    movq    \YBASE, %r14            /* Current row of Y */
    movq    \ZBASE, %r12            /* Base address of Z */

    movq    \QREG, %r10
    andq    $-4, %r10               /* Number of columns handled by AVX */
    xorl    %ebx, %ebx              /* i = 0 */

.Lmm3_outer\@:
    cmpq    \PREG, %rbx
    jge     .Lmm3_done\@

    /* Zero the current output row. */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax              /* j = 0 */

.Lmm3_zero_vector\@:
    cmpq    %r10, %rax
    jge     .Lmm3_zero_scalar_test\@
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zero_vector\@

.Lmm3_zero_scalar_test\@:
    cmpq    \QREG, %rax
    jge     .Lmm3_zero_done\@
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zero_scalar_test\@

.Lmm3_zero_done\@:
    movq    %r12, %r15              /* Current row of Z */
    xorl    %ebp, %ebp              /* k = 0 */

.Lmm3_k_test\@:
    cmpq    \RREG, %rbp
    jge     .Lmm3_k_done\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax              /* j = 0 */

.Lmm3_vector_test\@:
    cmpq    %r10, %rax
    jge     .Lmm3_scalar_test\@

    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lmm3_vector_test\@

.Lmm3_scalar_test\@:
    cmpq    \QREG, %rax
    jge     .Lmm3_j_done\@

    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)

    incq    %rax
    jmp     .Lmm3_scalar_test\@

.Lmm3_j_done\@:
    incq    %rbp
    leaq    (%r15,\QREG,8), %r15    /* Next row of Z */
    jmp     .Lmm3_k_test\@

.Lmm3_k_done\@:
    leaq    (%r13,\QREG,8), %r13    /* Next row of X */
    leaq    (%r14,\RREG,8), %r14    /* Next row of Y */
    incq    %rbx
    jmp     .Lmm3_outer\@

.Lmm3_done\@:
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* E = A * B: ni x nk times nk x nj. */
    MM3_PRODUCT %rdi, %rsi, %rdx, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D: nj x nm times nm x nl. */
    MM3_PRODUCT %rsi, %rcx, %r8, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F: ni x nj times nj x nl. */
    MM3_PRODUCT %rdi, %rcx, %rsi, 96(%rsp), %r9, 72(%rsp)

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
