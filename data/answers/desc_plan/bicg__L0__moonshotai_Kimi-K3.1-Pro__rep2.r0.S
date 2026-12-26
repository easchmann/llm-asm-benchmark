    .text
    .globl bicg
    .type bicg, @function
bicg:
    /* Capture the stack argument before changing the stack pointer. */
    movq    8(%rsp), %r10           /* r */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* m */
    movq    %rsi, %r13              /* n */
    movq    %rdx, %r14              /* current A row */
    movq    %rcx, %r15              /* s */
    movq    %r8, %rbx               /* q */
    movq    %r9, %rbp               /* p */

    movq    %r12, %r8
    andq    $-4, %r8                /* mv = m rounded down to a multiple of 4 */

    /* Initialize s to zero. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edi, %edi              /* j = 0 */

.Lzero_vector:
    cmpq    %r8, %rdi
    jge     .Lzero_scalar
    vmovupd %ymm0, (%r15,%rdi,8)
    addq    $4, %rdi
    jmp     .Lzero_vector

.Lzero_scalar:
    cmpq    %r12, %rdi
    jge     .Lrows_setup
    vmovsd  %xmm0, (%r15,%rdi,8)
    incq    %rdi
    jmp     .Lzero_scalar

.Lrows_setup:
    xorl    %esi, %esi              /* i = 0 */

.Lrow_loop:
    cmpq    %r13, %rsi
    jge     .Ldone

    vbroadcastsd (%r10,%rsi,8), %ymm1
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector q accumulator */
    vxorpd  %xmm6, %xmm6, %xmm6     /* scalar-tail q accumulator */
    xorl    %edi, %edi              /* j = 0 */

.Linner_vector:
    cmpq    %r8, %rdi
    jge     .Linner_scalar

    vmovupd (%r14,%rdi,8), %ymm2    /* A values */
    vmovupd (%rbp,%rdi,8), %ymm3    /* p values */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd (%r15,%rdi,8), %ymm4
    vmulpd  %ymm2, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rdi,8)

    addq    $4, %rdi
    jmp     .Linner_vector

.Linner_scalar:
    cmpq    %r12, %rdi
    jge     .Lreduce_q

    vmovsd  (%r14,%rdi,8), %xmm2    /* A[i*m+j] */
    vmovsd  (%rbp,%rdi,8), %xmm3    /* p[j] */
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6

    vmovsd  (%r15,%rdi,8), %xmm4
    vmulsd  %xmm2, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rdi,8)

    incq    %rdi
    jmp     .Linner_scalar

.Lreduce_q:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rsi,8)

    leaq    (%r14,%r12,8), %r14     /* advance A by one row */
    incq    %rsi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
