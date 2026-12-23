/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i <= n-2; i++) B[i] = (A[i-1]+A[i]+A[i+1])/3.0;
 *     for (i = 1; i <= n-2; i++) A[i] = (B[i-1]+B[i]+B[i+1])/3.0;
 * }
 *
 * Strategy: for 1 <= i <= n-5 a 4-lane AVX iteration computes i..i+3 at
 * once.  It loads src[i-1 .. i+4] (three overlapping 256-bit loads:
 * one at i-1, one at i, one at i+1) and stores dst[i .. i+3]; with
 * i <= n-5 every element touched stays inside src[0 .. n-1] and
 * dst[1 .. n-2] (elements 0 and n-1 are never written).  Element i=0
 * is never loaded via the three loads either (first load starts at
 * i-1 >= 0).  Leftover indices (i = first multiple past n-5 .. n-2,
 * at most 3 elements) are handled one at a time with scalar SSE2 ops.
 *
 * Bitwise exactness: the vector code evaluates per lane as
 * (src[i-1]+src[i]) + src[i+1], the same association as the C
 * expression, and vdivpd/vdivsd performs the same IEEE-754 double
 * division as the C "/ 3.0"; results are bit-identical to the
 * sequential code.
 */

    .text

/*
 * macro JPHASE src, dst
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for 1 <= i <= n-2
 *   expects: %r10 = n, %r11 = n-5, %r9 = n-2, %ymm7 = {3.0 x 4}
 *   clobbers: %rax, %r8, %ymm1-%ymm3, %xmm1-%xmm3
 */
.macro JPHASE src, dst
    mov     $1, %rax                    /* i = 1 */
    cmp     %r11, %rax                  /* any full vector possible? (i <= n-5) */
    jg      .Ltail_\@                   /* n <= 5: scalar only */
.Lvec_\@:
    lea     -8(\src, %rax, 8), %r8      /* %r8 = &src[i-1] */
    vmovupd (%r8), %ymm1                /* src[i-1 .. i+2] */
    vmovupd 8(%r8), %ymm2               /* src[i   .. i+3] */
    vmovupd 16(%r8), %ymm3              /* src[i+1 .. i+4] */
    vaddpd  %ymm2, %ymm1, %ymm1         /* lane k: src[i+k-1] + src[i+k] */
    vaddpd  %ymm3, %ymm1, %ymm1         /* lane k: ... + src[i+k+1] */
    vdivpd  %ymm7, %ymm1, %ymm1         /* lane k: / 3.0 */
    vmovupd %ymm1, (\dst, %rax, 8)      /* dst[i .. i+3] */
    add     $4, %rax
    cmp     %r11, %rax                  /* next i still <= n-5 ? */
    jle     .Lvec_\@
.Ltail_\@:
    cmp     %r9, %rax                   /* i <= n-2 ? */
    jg      .Lend_\@
.Lscl_\@:
    lea     -8(\src, %rax, 8), %r8      /* %r8 = &src[i-1] */
    vmovsd  (%r8), %xmm1                /* src[i-1] */
    vmovsd  8(%r8), %xmm2               /* src[i]   */
    vmovsd  16(%r8), %xmm3              /* src[i+1] */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vdivsd  %xmm7, %xmm1, %xmm1         /* / 3.0 */
    vmovsd  %xmm1, (\dst, %rax, 8)      /* dst[i] */
    inc     %rax
    cmp     %r9, %rax                   /* more? (i <= n-2) */
    jle     .Lscl_\@
.Lend_\@:
.endm

    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    /* System V AMD64: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    mov     %rsi, %r10                  /* %r10 = n (kept for both phases) */
    lea     -5(%r10), %r11              /* %r11 = n - 5 (vector loop bound) */
    lea     -2(%r10), %r9               /* %r9  = n - 2 (last inner index)  */
    vmovupd .LCc3(%rip), %ymm7          /* %ymm7 = {3.0, 3.0, 3.0, 3.0} */
    mov     %rdi, %rsi                  /* time-step counter */
.Ltime:
    JPHASE  %rdx, %rcx                  /* B[i] = (A[i-1]+A[i]+A[i+1])/3.0 */
    JPHASE  %rcx, %rdx                  /* A[i] = (B[i-1]+B[i]+B[i+1])/3.0 */
    dec     %rsi
    jnz     .Ltime
    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .balign 32
.LCc3:
    .double 3.0, 3.0, 3.0, 3.0

    .section .note.GNU-stack,"",@progbits
