    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* rows remaining: m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* current A row */
    movq    %rcx, %r15          /* x */
    movq    %r8,  %rbx          /* y */
    movq    %r9,  %rbp          /* current tmp element */

    movq    %r13, %r10
    andq    $-4, %r10           /* n rounded down to a multiple of 4 */
    movq    %r13, %r11
    shlq    $3, %r11            /* row stride in bytes: 8*n */

    /* Initialize all elements of y to zero. */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0

.Lzero_y_vector:
    cmpq    %r10, %rax
    jae     .Lzero_y_scalar
    vmovupd %ymm0, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_y_vector

.Lzero_y_scalar:
    cmpq    %r13, %rax
    jae     .Lrow_test
    vmovsd  %xmm0, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lzero_y_scalar

.Lrow_test:
    testq   %r12, %r12
    jle     .Ldone

    /* Compute tmp[i] = dot(A[i,:], x). */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Ldot_vector:
    cmpq    %r10, %rax
    jae     .Ldot_reduce
    vmovupd (%r14,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot_vector

.Ldot_reduce:
    /* Reduce the four accumulator lanes to one scalar in XMM0. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %r13, %rax
    jae     .Ldot_done
    vmovsd  (%r14,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot_scalar

.Ldot_done:
    vmovsd  %xmm0, (%rbp)
    vbroadcastsd (%rbp), %ymm3

    /* Update y[j] += A[i,j] * tmp[i]. */
    xorl    %eax, %eax

.Lupdate_y_vector:
    cmpq    %r10, %rax
    jae     .Lupdate_y_scalar
    vmovupd (%r14,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rbx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .Lupdate_y_vector

.Lupdate_y_scalar:
    cmpq    %r13, %rax
    jae     .Lrow_done
    vmovsd  (%r14,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rbx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lupdate_y_scalar

.Lrow_done:
    addq    %r11, %r14
    addq    $8, %rbp
    decq    %r12
    jmp     .Lrow_test

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
