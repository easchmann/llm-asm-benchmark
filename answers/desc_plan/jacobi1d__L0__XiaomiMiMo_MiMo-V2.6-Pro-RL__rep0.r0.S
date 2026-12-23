/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Per time step:
 *   for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *   for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 * The inner sweeps are vectorised with 4-wide packed doubles (AVX); a scalar
 * tail handles the remaining 0..3 elements.  The accumulation order is
 * (x[i-1] + x[i]) + x[i+1] and the division is a real division by 3.0, so the
 * results match the C expression bit for bit.
 */

/* One sweep: DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3.0, i = 1 .. n-2.
 *   r8 = vec_end  (exclusive bound of the 4-wide loop)
 *   r9 = n-1      (exclusive bound of the scalar loop)
 *   rax = i;  SRC/DST are the base registers of the source/destination arrays. */
.macro  sweep   SRC, DST
        mov     $1, %rax

.Lvec\@:
        cmp     %r8, %rax
        jae     .Lscal\@

        vmovupd -8(\SRC,%rax,8), %ymm0    /* src[i-1 .. i+2] */
        vmovupd  8(\SRC,%rax,8), %ymm1    /* src[i+1 .. i+4] */
        vshufpd $5, %ymm1, %ymm0, %ymm2   /* src[i   .. i+3] */
        vaddpd  %ymm2, %ymm0, %ymm3       /* src[i-1] + src[i]        */
        vaddpd  %ymm1, %ymm3, %ymm3       /*            + src[i+1]    */
        vdivpd  %ymm4, %ymm3, %ymm3       /*            / 3.0         */
        vmovupd %ymm3, (\DST,%rax,8)      /* dst[i .. i+3] */
        add     $4, %rax
        jmp     .Lvec\@

.Lscal\@:
        cmp     %r9, %rax
        jae     .Lswend\@

        vmovsd  -8(\SRC,%rax,8), %xmm0
        vmovsd   (\SRC,%rax,8), %xmm1
        vmovsd   8(\SRC,%rax,8), %xmm2
        vaddsd  %xmm1, %xmm0, %xmm3        /* src[i-1] + src[i]    */
        vaddsd  %xmm2, %xmm3, %xmm3        /*            + src[i+1]*/
        vdivsd  %xmm5, %xmm3, %xmm3        /*            / 3.0     */
        vmovsd  %xmm3, (\DST,%rax,8)
        add     $1, %rax
        jmp     .Lscal\@

.Lswend\@:
.endm

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        test    %rdi, %rdi
        jz      .Lret
        cmp     $3, %rsi
        jl      .Lret

        /* r8 = vec_end = 1 + ((n-2) & ~3),  r9 = scal_end = n-1 */
        lea     -2(%rsi), %r10
        and     $-4, %r10
        lea      1(%r10), %r8
        lea     -1(%rsi), %r9

        /* ymm4 = four times 3.0, xmm5 = scalar 3.0 */
        vmovupd .Lthree4(%rip), %ymm4
        vmovsd  .Lthree4(%rip), %xmm5

.Ltstep:
        sweep   %rdx, %rcx          /* A -> B */
        sweep   %rcx, %rdx          /* B -> A */
        dec     %rdi
        jnz     .Ltstep

        vzeroupper
.Lret:
        ret
        .size   jacobi1d, .-jacobi1d

        .section        .rodata
        .align  32
.Lthree4:
        .double 3.0, 3.0, 3.0, 3.0

        .section        .note.GNU-stack,"",@progbits
