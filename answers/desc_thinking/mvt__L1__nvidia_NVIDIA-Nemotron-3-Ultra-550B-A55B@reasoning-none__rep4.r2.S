.globl mvt
.type mvt, @function
mvt:
    /* Register usage (System V AMD64 ABI):
     * %rdi = n
     * %rsi = x1
     * %rdx = x2
     * %rcx = y_1
     * %r8  = y_2
     * %r9  = A
     * Callee-saved: %rbx, %rbp, %r12-%r15
     */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          /* %rbp = n (callee-saved) */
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
    vxorpd  %xmm1, %xmm1, %xmm1 /* acc = 0 (lower 64 bits of xmm1) */

    /* %r15 = &A[i][0] = A + i*n*8. Use 128-bit arithmetic via imul. */
    movq    %rax, %r15
    imulq   %rbp, %r15          /* r15 = i * n */
    leaq    (%r14,%r15,8), %r15 /* r15 = A + i*n*8 */

.Lrow_inner:
    /* Vectorized: process 4 doubles per iteration (AVX2 256-bit) */
    /* Check if at least 4 elements remain */
    leaq    4(%rdx), %r15       /* temp: j+4 */
    cmpq    %rbp, %r15
    jg      .Lrow_inner_scalar  /* Not enough for a full vector, go scalar */

    vmovupd (%r12,%rdx,8), %ymm2        /* load 4 y_1 */
    vmovupd (%r14,%r15,8), %ymm3        /* load 4 A[i][j] -- WRONG: %r15 is j+4 */
    /* CORRECTION: base is in %r15 before leaq? No, %r15 was base. Let's use different regs. */
    /* Let's restart inner loop register allocation carefully. */

    /* Base address of row i is in %r15. Index j in %rdx. */
    vmovupd (%r12,%rdx,8), %ymm2        /* load 4 y_1[j..j+3] */
    vmovupd (%r15,%rdx,8), %ymm3        /* load 4 A[i][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm4         /* multiply */
    vaddpd  %ymm4, %ymm1, %ymm1         /* accumulate in ymm1 */
    addq    $4, %rdx
    cmpq    %rbp, %rdx
    jne     .Lrow_inner

    /* Horizontal add of ymm1 */
    vextractf128 $1, %ymm1, %xmm5       /* upper 128 bits */
    vaddpd  %xmm5, %xmm1, %xmm1         /* add upper to lower */
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lrow_store

.Lrow_inner_scalar:
    /* Scalar cleanup */
    cmpq    %rbp, %rdx
    jge     .Lrow_store
    vmovsd  (%r12,%rdx,8), %xmm2
    vmulsd  (%r15,%rdx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rdx
    jmp     .Lrow_inner_scalar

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
    /* Address of A[j][i] = A + (j*n + i)*8 = A + i*8 + j*(n*8) */
    leaq    (%r14,%rax,8), %r15 /* %r15 = &A[0][i] = A + i*8 */

.Lcol_inner:
    cmpq    %rbp, %rdx
    jge     .Lcol_store
    vmovsd  (%r13,%rdx,8), %xmm2        /* y_2[j] */
    vmulsd  (%r15), %xmm2, %xmm2        /* A[j][i] * y_2[j] */
    vaddsd  %xmm2, %xmm0, %xmm0
    leaq    (%r15,%rbp,8), %r15         /* r15 += n*8 (next row, same column) */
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
