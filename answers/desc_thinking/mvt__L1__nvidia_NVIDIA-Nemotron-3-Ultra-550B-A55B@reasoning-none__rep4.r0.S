.globl mvt
.type mvt, @function
mvt:
    /* Register usage:
     * %rdi = n
     * %rsi = x1
     * %rdx = x2
     * %rcx = y_1
     * %r8  = y_2
     * %r9  = A
     */

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          /* %rbp = n */
    movq    %rsi, %r10          /* %r10 = x1 */
    movq    %rdx, %r11          /* %r11 = x2 */
    movq    %rcx, %r12          /* %r12 = y_1 */
    movq    %r8,  %r13          /* %r13 = y_2 */
    movq    %r9,  %r14          /* %r14 = A */

    testq   %rbp, %rbp
    jle     .Lend

    /* ================================================================
     * Phase 1: x1[i] += sum_j A[i][j] * y_1[j]   (row-major, unit stride)
     * ================================================================ */
    xorl    %eax, %eax          /* i = 0 */
.Lrow_loop:
    /* Load x1[i] */
    vmovsd  (%r10,%rax,8), %xmm0

    /* Inner loop over j */
    xorl    %edx, %edx          /* j = 0 */
    vxorpd  %xmm1, %xmm1, %xmm1 /* acc = 0 */

    leaq    (%r14,%rax,8), %r15 /* %r15 = &A[i][0] = A + i*n*8 */

.Lrow_inner:
    /* Process 4 doubles per iteration (AVX2 256-bit = 4 doubles) */
    cmpl    $4, %ebp
    jl      .Lrow_inner_scalar

    /* Vectorized inner loop */
    vmovupd (%r12,%rdx,8), %ymm2        /* load 4 y_1 */
    vmovupd (%r15,%rdx,8), %ymm3        /* load 4 A[i][j] */
    vmulpd  %ymm2, %ymm3, %ymm4         /* multiply */
    vaddpd  %ymm4, %xmm1, %xmm1         /* accumulate lower 128 bits */
    vextractf128 $1, %ymm4, %xmm5       /* upper 128 bits */
    vaddpd  %xmm5, %xmm1, %xmm1
    addq    $4, %rdx
    cmpl    %ebp, %edx
    jne     .Lrow_inner

    /* Horizontal add of xmm1 */
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lrow_store

.Lrow_inner_scalar:
    /* Scalar cleanup */
    cmpq    %rbp, %rdx
    jge     .Lrow_hadd
    vmovsd  (%r12,%rdx,8), %xmm2
    vmulsd  (%r15,%rdx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rdx
    jmp     .Lrow_inner_scalar

.Lrow_hadd:
    /* No vector accumulation needed */

.Lrow_store:
    vmovsd  %xmm0, (%r10,%rax,8)

    incq    %rax
    cmpq    %rbp, %rax
    jne     .Lrow_loop

    /* ================================================================
     * Phase 2: x2[i] += sum_j A[j][i] * y_2[j]   (column access, stride n)
     * ================================================================ */
    xorl    %eax, %eax          /* i = 0 */
.Lcol_loop:
    vmovsd  (%r11,%rax,8), %xmm0 /* load x2[i] */
    vxorpd  %xmm1, %xmm1, %xmm1 /* acc = 0 */

    xorq    %rdx, %rdx          /* j = 0 */
    leaq    (%r14,%rax,8), %r15 /* %r15 = &A[0][i] = A + i*8 */

.Lcol_inner:
    /* Scalar loop - strided access prevents easy vectorization */
    cmpq    %rbp, %rdx
    jge     .Lcol_store
    vmovsd  (%r13,%rdx,8), %xmm2        /* y_2[j] */
    vmulsd  (%r15), %xmm2, %xmm2        /* A[j][i] * y_2[j] */
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %rbp, %r15                  /* r15 += n*8 (next row, same column) */
    incq    %rdx
    jmp     .Lcol_inner

.Lcol_store:
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    cmpq    %rbp, %rax
    jne     .Lcol_loop

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
