/* jacobi2d: 5-point Jacobi stencil sweeps, x86-64 / AVX2
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Repeat tsteps times:
 *   B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 * for 1 <= i,j <= n-2 ; borders untouched.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/* ---------------------------------------------------------------------
 * One full sweep over the interior: \src -> \dst
 *
 * in:    \src, \dst  base pointers (left unmodified)
 *        %rsi = n, %r13 = n*8 (row stride in bytes), %ymm15 = {0.2 x4}
 * uses:  %rcx %rdx %r8 %r9 %r10 %r11 %r12 %ymm0
 * ------------------------------------------------------------------- */
.macro  SWEEP   src, dst
        mov     %rsi, %r8               /* interior row count = n-2  */
        sub     $2, %r8
        mov     \src, %r9               /* %r9  = &src[0][1]  (row above) */
        add     $8, %r9
        mov     \dst, %r11
        lea     8(%r11,%r13), %r11      /* %r11 = &dst[1][1]         */
.Lrow\@:
        lea     (%r9,%r13), %r10        /* %r10 = &src[i][1]   centre */
        lea     (%r10,%r13), %r12       /* %r12 = &src[i+1][1] below  */
        xor     %edx, %edx              /* byte offset inside the row */
        mov     %rsi, %rcx              /* interior col count = n-2   */
        sub     $2, %rcx
        cmp     $4, %rcx
        jb      .Ltail\@

        /* ---- 4 doubles per iteration ---- */
        .align  16
.Lvec\@:
        vmovupd (%r10,%rdx), %ymm0              /* src[i][j]      */
        vaddpd  -8(%r10,%rdx), %ymm0, %ymm0     /* src[i][j-1]    */
        vaddpd  8(%r10,%rdx), %ymm0, %ymm0      /* src[i][j+1]    */
        vaddpd  (%r12,%rdx), %ymm0, %ymm0       /* src[i+1][j]    */
        vaddpd  (%r9,%rdx), %ymm0, %ymm0        /* src[i-1][j]    */
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rdx)
        add     $32, %rdx
        sub     $4, %rcx
        cmp     $4, %rcx
        jae     .Lvec\@

.Ltail\@:
        test    %rcx, %rcx
        jz      .Lnextrow\@
        /* ---- scalar remainder (1..3 elements) ---- */
.Lsca\@:
        vmovsd  (%r10,%rdx), %xmm0
        vaddsd  -8(%r10,%rdx), %xmm0, %xmm0
        vaddsd  8(%r10,%rdx), %xmm0, %xmm0
        vaddsd  (%r12,%rdx), %xmm0, %xmm0
        vaddsd  (%r9,%rdx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rdx)
        add     $8, %rdx
        dec     %rcx
        jnz     .Lsca\@

.Lnextrow\@:
        add     %r13, %r9               /* advance one row */
        add     %r13, %r11
        dec     %r8
        jnz     .Lrow\@
.endm

/* ------------------------------------------------------------------- */
        .align  16
jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              /* tsteps (>= 1)   */
        mov     %rdx, %r14              /* A               */
        mov     %rcx, %r15              /* B               */
        mov     %rsi, %r13
        shl     $3, %r13                /* row stride n*8  */

        movabsq $0x3FC999999999999A, %rax       /* (double)0.2 */
        vmovq   %rax, %xmm15
        vbroadcastsd %xmm15, %ymm15

.Ltloop:
        SWEEP   %r14, %r15              /* A -> B */
        SWEEP   %r15, %r14              /* B -> A */
        dec     %rbx
        jnz     .Ltloop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d
        .section .note.GNU-stack,"",@progbits
