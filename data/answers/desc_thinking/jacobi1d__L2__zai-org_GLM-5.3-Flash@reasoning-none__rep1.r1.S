/*
 * jacobi1d -- tsteps iterations of a 3-point Jacobi stencil.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * Per time step, for interior points 1 <= i <= n-2 (boundary elements
 * A[0], A[n-1], B[0], B[n-1] are never written):
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *
 * GNU as AT&T syntax: every register is prefixed with '%', immediates
 * with '$', and memory operands use disp(base,index,scale) notation.
 * Each triple is summed in strict left-to-right FP order,
 * (src[i-1] + src[i]) + src[i+1], and divided by exactly 3.0 with a
 * true divide (divpd/divsd), matching the scalar C expression.
 *
 * Register usage:
 *   rdi  tsteps counter            xmm0-xmm4  scratch
 *   rsi  n (kept)                  xmm6       {3.0, 3.0}
 *   rdx  A base (kept)
 *   rcx  B base (kept)
 *   r8   src base    r9  dst base
 *   r10  k: output offset in elements (byte offset = k*8)
 *   r11  m = n-2     rax  loop limits / scratch
 */

        .section .rodata
        .p2align 4
.Lconst3:
        .double 3.0
        .double 3.0

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* xmm6 = {3.0, 3.0}: divisor for both lanes of every vector */
        movapd  .Lconst3(%rip), %xmm6

.Ltimestep:                     /* rdi = steps remaining, rdx = A, rcx = B */
        mov     %rdx, %r8       /* first half step: src = A, dst = B */
        mov     %rcx, %r9

.Lhalfstep:                     /* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
        leaq    -2(%rsi), %r11  /* r11 = m = n - 2 interior points */
        mov     %r11, %rax
        andq    $-4, %rax       /* rax = m rounded down to a multiple of 4 */
        xorl    %r10d, %r10d    /* r10 = k = 0 (offset in elements) */
        cmpq    %rax, %r10
        jae     .Lpair

        .p2align 4
.Lmain4:                        /* main loop: outputs i = k+1 .. k+4 */
        movupd  (%r8,%r10,8), %xmm0       /* [src[k],   src[k+1]] */
        movupd  8(%r8,%r10,8), %xmm1     /* [src[k+1], src[k+2]] */
        movupd  16(%r8,%r10,8), %xmm2    /* [src[k+2], src[k+3]] */
        movupd  24(%r8,%r10,8), %xmm3    /* [src[k+3], src[k+4]] */
        movupd  32(%r8,%r10,8), %xmm4    /* [src[k+4], src[k+5]] */
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0             /* [out(k+1), out(k+2)] */
        divpd   %xmm6, %xmm0
        movupd  %xmm0, 8(%r9,%r10,8)     /* dst[k+1], dst[k+2] */
        addpd   %xmm3, %xmm2
        addpd   %xmm4, %xmm2             /* [out(k+3), out(k+4)] */
        divpd   %xmm6, %xmm2
        movupd  %xmm2, 24(%r9,%r10,8)    /* dst[k+3], dst[k+4] */
        addq    $4, %r10
        cmpq    %rax, %r10
        jb      .Lmain4

.Lpair:                         /* leftover: 0 or 2 more points */
        mov     %r11, %rax
        andq    $-2, %rax       /* m rounded down to even */
        cmpq    %rax, %r10
        jae     .Lscalar
.Lpair2:
        movupd  (%r8,%r10,8), %xmm0
        movupd  8(%r8,%r10,8), %xmm1
        movupd  16(%r8,%r10,8), %xmm2
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0             /* [out(k+1), out(k+2)] */
        divpd   %xmm6, %xmm0
        movupd  %xmm0, 8(%r9,%r10,8)     /* dst[k+1], dst[k+2] */
        addq    $2, %r10
        cmpq    %rax, %r10
        jb      .Lpair2

.Lscalar:                       /* one more point when m is odd */
        cmpq    %r11, %r10
        jae     .Lpassdone
        movsd   (%r8,%r10,8), %xmm0      /* src[i-1] */
        movsd   8(%r8,%r10,8), %xmm1     /* src[i]   */
        addsd   %xmm1, %xmm0
        movsd   16(%r8,%r10,8), %xmm1    /* src[i+1] */
        addsd   %xmm1, %xmm0
        divsd   %xmm6, %xmm0
        movsd   %xmm0, 8(%r9,%r10,8)     /* dst[i]   */

.Lpassdone:
        xchgq   %r8, %r9        /* swap src and dst for the next half step */
        cmpq    %rcx, %r8       /* finished A->B; now run B->A */
        je      .Lhalfstep
        decq    %rdi            /* finished B->A; do the next time step */
        jnz     .Ltimestep
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
