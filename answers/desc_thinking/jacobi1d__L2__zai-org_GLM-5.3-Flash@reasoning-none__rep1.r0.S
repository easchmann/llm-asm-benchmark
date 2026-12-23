/*
 * jacobi1d -- tsteps iterations of a 3-point Jacobi stencil.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Per time step, for interior points 1 <= i <= n-2 (boundary elements
 * A[0], A[n-1], B[0], B[n-1] are never written):
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * Implementation: SSE2 only (2 doubles per vector), therefore it runs on
 * any x86-64 CPU.  Each triple is computed in strict left-to-right FP
 * order via the pairwise pattern (src[i-1]+src[i]) + src[i+1], and divided
 * by exactly 3.0 (true division, no reciprocal multiply), so every result
 * is bit-identical to the scalar C expression.
 *
 * Register usage:
 *   rdi  tsteps counter            xmm0-xmm4  scratch
 *   rsi  n (kept)                  xmm6       {3.0, 3.0}
 *   rdx  A base (kept)
 *   rcx  B base (kept)
 *   r8   src base    r9  dst base
 *   r10  k: current offset in elements (byte offset = k*8)
 *   r11  m = n-2     rax  loop limits / scratch
 */

        .section .rodata
        .align 16
.Lconst3:
        .double 3.0
        .double 3.0

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* xmm6 = {3.0, 3.0}: divisor for both lanes of every vector */
        movapd  xmm6, [rip + .Lconst3]

.Ltimestep:                     /* rdi = steps remaining, rdx = A, rcx = B */
        mov     r8, rdx         /* first half step: src = A, dst = B */
        mov     r9, rcx

.Lhalfstep:                     /* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
        mov     r11, rsi
        sub     r11, 2          /* r11 = m = n - 2 interior points */
        mov     rax, r11
        and     rax, -4         /* rax = m rounded down to a multiple of 4 */
        xor     r10d, r10d      /* r10 = k = 0 (offset in elements) */
        cmp     r10, rax
        jae     .Lpair

        .p2align 4
.Lmain4:                        /* main loop: outputs i = k+1 .. k+4 */
        movupd  xmm0, [r8 + r10*8]        /* [src[k],   src[k+1]] */
        movupd  xmm1, [r8 + r10*8 + 8]    /* [src[k+1], src[k+2]] */
        movupd  xmm2, [r8 + r10*8 + 16]   /* [src[k+2], src[k+3]] */
        movupd  xmm3, [r8 + r10*8 + 24]   /* [src[k+3], src[k+4]] */
        movupd  xmm4, [r8 + r10*8 + 32]   /* [src[k+4], src[k+5]] */
        addpd   xmm0, xmm1      /* [src[k]+src[k+1],   src[k+1]+src[k+2]] */
        addpd   xmm0, xmm2      /* [out(k+1), out(k+2)] */
        divpd   xmm0, xmm6
        movupd  [r9 + r10*8 + 8], xmm0    /* dst[k+1], dst[k+2] */
        addpd   xmm2, xmm3      /* [src[k+2]+src[k+3], src[k+3]+src[k+4]] */
        addpd   xmm2, xmm4      /* [out(k+3), out(k+4)] */
        divpd   xmm2, xmm6
        movupd  [r9 + r10*8 + 24], xmm2   /* dst[k+3], dst[k+4] */
        add     r10, 4
        cmp     r10, rax
        jb      .Lmain4

.Lpair:                         /* leftover: 0 or 2 more points */
        mov     rax, r11
        and     rax, -2         /* m rounded down to even */
        cmp     r10, rax
        jae     .Lscalar
.Lpair2:
        movupd  xmm0, [r8 + r10*8]
        movupd  xmm1, [r8 + r10*8 + 8]
        movupd  xmm2, [r8 + r10*8 + 16]
        addpd   xmm0, xmm1
        addpd   xmm0, xmm2
        divpd   xmm0, xmm6
        movupd  [r9 + r10*8 + 8], xmm0    /* dst[k+1], dst[k+2] */
        add     r10, 2
        cmp     r10, rax
        jb      .Lpair2

.Lscalar:                       /* one more point when m is odd */
        cmp     r10, r11
        jae     .Lpassdone
        movsd   xmm0, [r8 + r10*8]        /* src[i-1] */
        movsd   xmm1, [r8 + r10*8 + 8]    /* src[i]   */
        addsd   xmm0, xmm1
        movsd   xmm1, [r8 + r10*8 + 16]   /* src[i+1] */
        addsd   xmm0, xmm1
        divsd   xmm0, xmm6
        movsd   [r9 + r10*8 + 8], xmm0    /* dst[i]   */

.Lpassdone:
        xchg    r8, r9          /* swap src and dst for the next half step */
        cmp     r8, rcx
        je      .Lhalfstep      /* finished A->B; now run B->A */
        dec     rdi             /* finished B->A; do the next time step */
        jnz     .Ltimestep
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
