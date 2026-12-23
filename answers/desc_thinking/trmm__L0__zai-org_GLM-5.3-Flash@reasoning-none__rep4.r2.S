/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes, for every i in [0,m) and j in [0,n):
 *
 *     B[i*n+j] = alpha * ( B[i*n+j] + sum_{k=i+1}^{m-1} A[k*m+i] * B[k*n+j] )
 *
 * Only elements A[k][i] with k > i of the unit lower triangular A are used
 * (k*m + i addressing, row-major); the diagonal and above are ignored.
 *
 * Rows of B are processed top-down so that every read of B[k*n+j] (k > i)
 * still sees the original value, exactly as in the reference loop: row i of
 * B is a pure function of the original rows below it, so updating row i
 * never interferes with other rows.
 *
 * Implementation: per row i of B, the innermost k-summation is applied to
 * whole 16-double column blocks (4 x ymm), then whole 4-double blocks (1 x
 * ymm), then a scalar tail (0..3 columns).  Per element the FP operation
 * order is identical to the reference (mul then add, ascending k, final
 * multiply by alpha), so results are bit-exact.  Only SSE2/AVX/AVX2
 * instructions are used (no AVX-512, no FMA contraction).
 *
 * vmovsd is used only in its plain two-operand memory-load / store forms
 * (scalar tail accumulators), which are portable across assembler versions;
 * the upper lanes of the tail accumulators are never read.
 *
 * System V AMD64 ABI: m -> rdi, n -> rsi, alpha -> xmm0, A -> rdx, B -> rcx.
 * B is kept in rbp (callee-saved); rcx is reused as the k-loop counter.
 */

    .text
    .globl  trmm
    .type   trmm, @function
    .p2align 4
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %rbp              /* rbp = B                                */

    vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha broadcast                */
    vmovapd %xmm0, %xmm7            /* xmm7  = alpha scalar (for tail loop)   */

    xorl    %r9d, %r9d              /* i = 0                                  */

    .p2align 4
.Lrow:
    /* rbx = B + i*n*8  (row i of B); rbp holds B */
    movq    %r9, %rbx
    imulq   %rsi, %rbx
    shlq    $3, %rbx
    addq    %rbp, %rbx

    /* r15 = B + (i+1)*n*8  (row i+1 of B) */
    leaq    (%rbx,%rsi,8), %r15

    /* r12 = A + ((i+1)*m + i)*8 : first A[k][i] with k = i+1 */
    movq    %r9, %rax
    imulq   %rdi, %rax              /* i*m */
    addq    %r9, %rax               /* i*m + i */
    shlq    $3, %rax
    leaq    (%rdx,%rax), %r12
    leaq    (%r12,%rdi,8), %r12

    /* r13 = number of k terms = m - 1 - i */
    movq    %rdi, %r13
    subq    %r9, %r13
    decq    %r13

    leaq    -16(%rsi), %r14         /* bound: j <= n-16 for 16-wide blocks    */
    xorl    %r10d, %r10d            /* jb = 0                                 */

    .p2align 4
.Lblk16:
    cmpq    %r14, %r10
    jg      .Lblk4

    /* acc0..acc3 = B[i][jb .. jb+15] */
    vmovupd (%rbx,%r10,8), %ymm0
    vmovupd 32(%rbx,%r10,8), %ymm1
    vmovupd 64(%rbx,%r10,8), %ymm2
    vmovupd 96(%rbx,%r10,8), %ymm3

    movq    %r13, %rcx
    testq   %rcx, %rcx
    jz      .LnoK16
    movq    %r12, %rax              /* rax walks A[k][i], stride m            */
    leaq    (%r15,%r10,8), %r11     /* r11 walks B[k][jb], stride n           */

    .p2align 4
.Lk16:
    vbroadcastsd (%rax), %ymm4      /* A[k][i] in all lanes */
    leaq    (%rax,%rdi,8), %rax     /* next k: +m elements */
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  64(%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  96(%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    leaq    (%r11,%rsi,8), %r11     /* next row of B */
    decq    %rcx
    jnz     .Lk16
.LnoK16:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rbx,%r10,8)
    vmovupd %ymm1, 32(%rbx,%r10,8)
    vmovupd %ymm2, 64(%rbx,%r10,8)
    vmovupd %ymm3, 96(%rbx,%r10,8)

    addq    $16, %r10
    jmp     .Lblk16

.Lblk4:
    leaq    -4(%rsi), %r14          /* bound: j <= n-4 for 4-wide blocks */
.Lb4top:
    cmpq    %r14, %r10
    jg      .Ltail

    vmovupd (%rbx,%r10,8), %ymm0
    movq    %r13, %rcx
    testq   %rcx, %rcx
    jz      .LnoK4
    movq    %r12, %rax
    leaq    (%r15,%r10,8), %r11

    .p2align 4
.Lk4:
    vbroadcastsd (%rax), %ymm4      /* A[k][i] */
    leaq    (%rax,%rdi,8), %rax
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    leaq    (%r11,%rsi,8), %r11
    decq    %rcx
    jnz     .Lk4
.LnoK4:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r10,8)

    addq    $4, %r10
    jmp     .Lb4top

.Ltail:
.Lttop:
    cmpq    %rsi, %r10
    jge     .Lrowdone

    vmovsd  (%rbx,%r10,8), %xmm0    /* acc = B[i][j] */
    movq    %r13, %rcx
    testq   %rcx, %rcx
    jz      .LnoKt
    movq    %r12, %rax
    leaq    (%r15,%r10,8), %r11
.Lkt:
    vmovsd  (%rax), %xmm2           /* A[k][i] */
    vmulsd  (%r11), %xmm2, %xmm2    /* * B[k][j] */
    vaddsd  %xmm2, %xmm0, %xmm0
    leaq    (%rax,%rdi,8), %rax
    leaq    (%r11,%rsi,8), %r11
    decq    %rcx
    jnz     .Lkt
.LnoKt:
    vmulsd  %xmm7, %xmm0, %xmm0     /* * alpha */
    vmovsd  %xmm0, (%rbx,%r10,8)

    addq    $1, %r10
    jmp     .Lttop

.Lrowdone:
    addq    $1, %r9
    cmpq    %rdi, %r9
    jl      .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
