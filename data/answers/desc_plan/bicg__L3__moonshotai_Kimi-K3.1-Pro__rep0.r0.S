    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    /* Load the seventh argument before modifying the stack pointer. */
    movq    8(%rsp), %r11

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* m */
    movq    %rsi, %r13              /* rows remaining = n */
    movq    %rdx, %r14              /* current A row */
    movq    %rcx, %r15              /* s */
    movq    %r8,  %rbx              /* current q output pointer */
    movq    %r9,  %rbp              /* p */

    movq    %r12, %r10
    shlq    $3, %r10                /* rowBytes = 8*m */

    movq    %r12, %r8
    andq    $-4, %r8
    shlq    $3, %r8                 /* vectorEnd = 8*(m & ~3) */

    /* Initialize all m elements of s to zero. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lzero_vector_test:
    cmpq    %r8, %rax
    jae     .Lzero_scalar_test
    vmovupd %ymm0, (%r15,%rax)
    addq    $32, %rax
    jmp     .Lzero_vector_test

.Lzero_scalar_test:
    cmpq    %r10, %rax
    jae     .Lrow_test
    vmovsd  %xmm0, (%r15,%rax)
    addq    $8, %rax
    jmp     .Lzero_scalar_test

.Lrow_test:
    testq   %r13, %r13
    je      .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator for q[i] */
    vbroadcastsd (%r11), %ymm3      /* r[i] in every lane */
    xorl    %eax, %eax

.Lrow_vector_test:
    cmpq    %r8, %rax
    jae     .Lreduce_q

    vmovupd (%r14,%rax), %ymm1      /* four elements of A */
    vmovupd (%rbp,%rax), %ymm2      /* four elements of p */
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm3, %ymm1, %ymm1     /* A values times r[i] */
    vmovupd (%r15,%rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rax)

    addq    $32, %rax
    jmp     .Lrow_vector_test

.Lreduce_q:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lrow_scalar_test:
    cmpq    %r10, %rax
    jae     .Lrow_finish

    vmovsd  (%r14,%rax), %xmm1      /* A[i,j] */
    vmulsd  (%rbp,%rax), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     /* add A[i,j]*p[j] to q[i] */

    vmulsd  %xmm3, %xmm1, %xmm1     /* A[i,j]*r[i] */
    vmovsd  (%r15,%rax), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%rax)

    addq    $8, %rax
    jmp     .Lrow_scalar_test

.Lrow_finish:
    vmovsd  %xmm0, (%rbx)

    addq    %r10, %r14              /* next A row */
    addq    $8, %r11                /* next r element */
    addq    $8, %rbx                /* next q element */
    decq    %r13
    jmp     .Lrow_test

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
