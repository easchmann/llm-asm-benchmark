/* atax: y = A^T (A x), computed row by row.
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Uses AVX/AVX2 (VEX-encoded SSE2/AVX ops, no FMA, no AVX-512).
 * Does not call any other function.
 */

    .text
    .globl atax
    .type  atax, @function

atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12          /* r12 = m                 */
    movq  %rsi, %r13          /* r13 = n                 */
    movq  %rcx, %rbx          /* rbx = x                 */
    movq  %r8,  %r14          /* r14 = y                 */
    movq  %r9,  %r15          /* r15 = tmp               */
    movq  %rdx, %r8           /* r8  = current row of A  */

    movq  %r13, %r11
    andq  $-4, %r11           /* r11 = n rounded down to multiple of 4 */

    /* ---- y[0..n-1] = 0 ---- */
    vxorpd %ymm0, %ymm0, %ymm0
    xorl  %eax, %eax
.Lzero_vec:
    cmpq  %r11, %rax
    jge   .Lzero_tail
    vmovupd %ymm0, (%r14,%rax,8)
    addq  $4, %rax
    jmp   .Lzero_vec
.Lzero_tail:
    cmpq  %r13, %rax
    jge   .Lzero_done
    movq  $0, (%r14,%rax,8)
    incq  %rax
    jmp   .Lzero_tail
.Lzero_done:

    /* ---- for each row i ---- */
    xorl  %r10d, %r10d        /* r10 = i */
.Lrow:
    cmpq  %r12, %r10
    jge   .Ldone

    /* t = sum_j A[i][j] * x[j] */
    vxorpd %ymm1, %ymm1, %ymm1
    xorl  %eax, %eax
.Ldot_vec:
    cmpq  %r11, %rax
    jge   .Ldot_reduce
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd  (%rbx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq  $4, %rax
    jmp   .Ldot_vec
.Ldot_reduce:
    /* horizontal sum of ymm1 into xmm1[0] */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Ldot_tail:
    cmpq  %r13, %rax
    jge   .Ldot_done
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  (%rbx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq  %rax
    jmp   .Ldot_tail
.Ldot_done:
    /* tmp[i] = t */
    vmovsd %xmm1, (%r15,%r10,8)

    /* y[j] += A[i][j] * t */
    vbroadcastsd %xmm1, %ymm3
    xorl  %eax, %eax
.Ly_vec:
    cmpq  %r11, %rax
    jge   .Ly_tail
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%r14,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    addq  $4, %rax
    jmp   .Ly_vec
.Ly_tail:
    cmpq  %r13, %rax
    jge   .Ly_done
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    incq  %rax
    jmp   .Ly_tail
.Ly_done:

    /* advance to next row of A: r8 += n*8 */
    leaq  (%r8,%r13,8), %r8
    incq  %r10
    jmp   .Lrow

.Ldone:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
