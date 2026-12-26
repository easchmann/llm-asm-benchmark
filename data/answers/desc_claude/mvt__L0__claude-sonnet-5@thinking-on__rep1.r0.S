/* x86-64 AT&T syntax, SysV ABI, AVX2 */
/* void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) */

    .text
    .globl mvt
    .type mvt,@function
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    pushq %r12
    pushq %r13

    movq %rdi, %r12
    andq $-4, %r12          /* r12 = n rounded down to multiple of 4 */

    /* ---------------------------------------------------------
       First loop:
         for i: x1[i] += sum_j A[i*n+j] * y_1[j]
       (rows of A are contiguous, so this is straightforward)
       --------------------------------------------------------- */
    xorq %r10, %r10          /* i = 0 */
.L1_outer:
    cmpq %rdi, %r10
    jge  .L1_outer_end

    movq %r10, %rax
    imulq %rdi, %rax
    leaq (%r9,%rax,8), %r11  /* r11 = &A[i*n] */

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r13, %r13          /* j = 0 */

.L1_vec:
    cmpq %r12, %r13
    jge  .L1_vec_end
    vmovupd (%r11,%r13,8), %ymm1
    vmovupd (%rcx,%r13,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq $4, %r13
    jmp .L1_vec
.L1_vec_end:

    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    /* xmm0[0] = horizontal sum */

.L1_scalar:
    cmpq %rdi, %r13
    jge  .L1_scalar_end
    vmovsd (%r11,%r13,8), %xmm2
    vmovsd (%rcx,%r13,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %r13
    jmp .L1_scalar
.L1_scalar_end:

    vmovsd (%rsi,%r10,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%r10,8)

    incq %r10
    jmp .L1_outer
.L1_outer_end:

    /* ---------------------------------------------------------
       Second loop (loop order swapped, same accumulation order):
         original: for i: for j: x2[i] += A[j*n+i]*y_2[j]
         swapped : for j: for i: x2[i] += A[j*n+i]*y_2[j]
       For fixed i, j still increases 0..n-1 in the same order,
       so the floating point result is identical, and now the
       inner loop accesses A[j*n + i] contiguously in i.
       --------------------------------------------------------- */
    xorq %r10, %r10          /* j = 0 */
.L2_outer:
    cmpq %rdi, %r10
    jge  .L2_outer_end

    vmovsd (%r8,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0        /* broadcast y_2[j] */

    movq %r10, %rax
    imulq %rdi, %rax
    leaq (%r9,%rax,8), %r11          /* r11 = &A[j*n] */

    xorq %r13, %r13                  /* i = 0 */

.L2_vec:
    cmpq %r12, %r13
    jge  .L2_vec_end
    vmovupd (%r11,%r13,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%r13,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r13,8)
    addq $4, %r13
    jmp .L2_vec
.L2_vec_end:

.L2_scalar:
    cmpq %rdi, %r13
    jge  .L2_scalar_end
    vmovsd (%r11,%r13,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx,%r13,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%r13,8)
    incq %r13
    jmp .L2_scalar
.L2_scalar_end:

    incq %r10
    jmp .L2_outer
.L2_outer_end:

    popq %r13
    popq %r12
    ret
    .size mvt, .-mvt
