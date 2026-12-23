/* jacobi1d: AVX implementation
 *   void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1])/3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1])/3.0;
 * }
 *
 * Uses true division by 3.0 (vdivpd/vdivsd) so results are bit-identical
 * to the scalar C code.
 */

        .section .rodata
        .align  8
.LC3:
        .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* One sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3 for i = 1 .. n-2
 * Element i corresponds to loop counter k = i-1, k = 0 .. count-1 where
 * count = n-2 is held in %r8.  Reads src[k], src[k+1], src[k+2] (i.e.
 * byte offsets 0, 8, 16 from src+8*k) and writes dst at offset 8+8*k.
 * Clobbers: %rax, %r9, %ymm0, %ymm1.  %ymm15 must hold 3.0 broadcast.
 */
.macro  SWEEP src, dst
        xorq    %rax, %rax              /* k = 0 */
        movq    %r8, %r9
        andq    $-8, %r9                /* count rounded down to 8 */
        jz      .Ltail4\@
.Lloop8\@:
        vmovupd (\src,%rax,8), %ymm0            /* s[k+0..k+3]   */
        vmovupd 32(\src,%rax,8), %ymm1          /* s[k+4..k+7]   */
        vaddpd  8(\src,%rax,8), %ymm0, %ymm0    /* + s[k+1..k+4] */
        vaddpd  40(\src,%rax,8), %ymm1, %ymm1   /* + s[k+5..k+8] */
        vaddpd  16(\src,%rax,8), %ymm0, %ymm0   /* + s[k+2..k+5] */
        vaddpd  48(\src,%rax,8), %ymm1, %ymm1   /* + s[k+6..k+9] */
        vdivpd  %ymm15, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, 8(\dst,%rax,8)
        vmovupd %ymm1, 40(\dst,%rax,8)
        addq    $8, %rax
        cmpq    %r9, %rax
        jb      .Lloop8\@
.Ltail4\@:
        leaq    4(%rax), %r9
        cmpq    %r8, %r9
        ja      .Ltail1\@
        vmovupd (\src,%rax,8), %ymm0
        vaddpd  8(\src,%rax,8), %ymm0, %ymm0
        vaddpd  16(\src,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%rax,8)
        addq    $4, %rax
.Ltail1\@:
        cmpq    %r8, %rax
        jae     .Ldonesweep\@
.Lloop1\@:
        vmovsd  (\src,%rax,8), %xmm0
        vaddsd  8(\src,%rax,8), %xmm0, %xmm0
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%rax,8)
        addq    $1, %rax
        cmpq    %r8, %rax
        jb      .Lloop1\@
.Ldonesweep\@:
.endm

jacobi1d:
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Lret
        movq    %rsi, %r8
        subq    $2, %r8                 /* count = n - 2 */
        jle     .Lret                   /* no interior points */

        vbroadcastsd .LC3(%rip), %ymm15 /* { 3.0, 3.0, 3.0, 3.0 } */

.Louter:
        SWEEP   %rdx, %rcx              /* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
        SWEEP   %rcx, %rdx              /* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
        decq    %rdi
        jnz     .Louter

        vzeroupper
.Lret:
        ret

        .size   jacobi1d, .-jacobi1d
        .section .note.GNU-stack,"",@progbits
