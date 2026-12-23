/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *   for i in [1, n-2]: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i in [1, n-2]: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * AVX implementation (4 doubles per iteration), exact division by 3.0.
 */

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text

/* One sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3 for i = 1 .. n-2
 * Uses: r9  = m = n-2   (number of updated elements)
 *       r10 = running element index k (i = k+1)
 *       r11 = scratch
 *       ymm0..ymm2 scratch, ymm3 = {3.0,3.0,3.0,3.0}
 */
    .macro SWEEP src, dst
    xorq    %r10, %r10              /* k = 0 */
    movq    %r9, %r11
    subq    $4, %r11                /* r11 = m - 4 */
    js      2f                      /* fewer than 4 elements: scalar only */
    .align 16
1:
    vmovupd (\src,%r10,8), %ymm0    /* src[k+0 .. k+3]  == src[i-1 ..] */
    vmovupd 8(\src,%r10,8), %ymm1   /* src[k+1 .. k+4]  == src[i   ..] */
    vmovupd 16(\src,%r10,8), %ymm2  /* src[k+2 .. k+5]  == src[i+1 ..] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(\dst,%r10,8)   /* dst[k+1 .. k+4]  == dst[i   ..] */
    addq    $4, %r10
    cmpq    %r11, %r10
    jle     1b
2:
    cmpq    %r9, %r10
    jge     4f
    .align 16
3:
    vmovsd  (\src,%r10,8), %xmm0
    vaddsd  8(\src,%r10,8), %xmm0, %xmm0
    vaddsd  16(\src,%r10,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(\dst,%r10,8)
    incq    %r10
    cmpq    %r9, %r10
    jl      3b
4:
    .endm

    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    pushq   %rbx

    testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
    jle     .Ldone
    cmpq    $3, %rsi                /* n < 3 -> nothing to do */
    jl      .Ldone

    movq    %rsi, %r9
    subq    $2, %r9                 /* m = n - 2 >= 1 */
    movq    %rdi, %rbx              /* loop counter over time steps */

    vbroadcastsd .Lthree(%rip), %ymm3

    .align 16
.Ltstep:
    SWEEP   %rdx, %rcx              /* A -> B */
    SWEEP   %rcx, %rdx              /* B -> A */
    decq    %rbx
    jnz     .Ltstep

    vzeroupper
.Ldone:
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
