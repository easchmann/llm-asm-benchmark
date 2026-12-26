/* jacobi1d: 1-D Jacobi stencil, AVX implementation
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0;
 *   }
 *
 * System V AMD64:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* ---------------------------------------------------------------------------
 * Sweep macro.
 *   \src  : register holding source base pointer
 *   \dst  : register holding destination base pointer
 *   \lbl  : unique label suffix
 *
 * Clobbers: r8, r9, ymm0-ymm3, xmm0-xmm3.  Uses r10 = n-1 (count bound),
 * ymm15 = broadcast 1/3.0.
 * ------------------------------------------------------------------------- */
.macro SWEEP src, dst, lbl
        movq    $1, %r8                 /* i = 1 */
        movq    %r10, %r9               /* r9 = n-1 (exclusive bound) */
        subq    %r8, %r9                /* r9 = n-2 = number of elements */
        /* r9 = count of i values: i = 1 .. n-2 */
        cmpq    $4, %r9
        jb      .Ltail_\lbl

        /* vectorized main part: process 4 elements per iteration */
        movq    %r9, %rax
        andq    $-4, %rax               /* rax = count rounded down to mult of 4 */
        addq    $1, %rax                /* rax = end index (exclusive) for vector part */
.Lvec_\lbl:
        /* load src[i-1], src[i], src[i+1] as unaligned 4-double vectors */
        vmovupd -8(\src,%r8,8), %ymm0
        vmovupd (\src,%r8,8), %ymm1
        vmovupd 8(\src,%r8,8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (\dst,%r8,8)
        addq    $4, %r8
        cmpq    %rax, %r8
        jb      .Lvec_\lbl

.Ltail_\lbl:
        cmpq    %r10, %r8               /* while (i < n-1) */
        jae     .Ldone_\lbl
.Lscalar_\lbl:
        vmovsd  -8(\src,%r8,8), %xmm0
        vaddsd  (\src,%r8,8), %xmm0, %xmm0
        vaddsd  8(\src,%r8,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst,%r8,8)
        addq    $1, %r8
        cmpq    %r10, %r8
        jb      .Lscalar_\lbl
.Ldone_\lbl:
.endm

jacobi1d:
        /* n >= 3, tsteps >= 1 guaranteed by contract, but be safe anyway. */
        testq   %rdi, %rdi
        jle     .Lret
        cmpq    $3, %rsi
        jl      .Lret

        pushq   %rbx
        pushq   %r12

        movq    %rdi, %rbx              /* rbx = tsteps */
        movq    %rsi, %r10
        subq    $1, %r10                /* r10 = n-1 : exclusive loop bound */
        movq    %rdx, %r11              /* r11 = A */
        movq    %rcx, %r12              /* r12 = B */

        /* ymm15 = { 1/3, 1/3, 1/3, 1/3 } -- multiply instead of divide is NOT
         * bit-identical to division by 3.0, so we must really divide.
         * Keep 3.0 in ymm14 and use vdivpd for exact semantics. */
        vbroadcastsd .LC_three(%rip), %ymm14

.Ltstep:
        /* ---- sweep 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ---- */
        movq    $1, %r8
        movq    %r10, %r9
        subq    $1, %r9                 /* count = n-2 */
        cmpq    $4, %r9
        jb      .Lt1

        movq    %r9, %rax
        andq    $-4, %rax
        addq    $1, %rax
.Lv1:
        vmovupd -8(%r11,%r8,8), %ymm0
        vmovupd (%r11,%r8,8), %ymm1
        vmovupd 8(%r11,%r8,8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%r8,8)
        addq    $4, %r8
        cmpq    %rax, %r8
        jb      .Lv1
.Lt1:
        cmpq    %r10, %r8
        jae     .Lsweep2
.Ls1:
        vmovsd  -8(%r11,%r8,8), %xmm0
        vaddsd  (%r11,%r8,8), %xmm0, %xmm0
        vaddsd  8(%r11,%r8,8), %xmm0, %xmm0
        vdivsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%r8,8)
        addq    $1, %r8
        cmpq    %r10, %r8
        jb      .Ls1

.Lsweep2:
        /* ---- sweep 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ---- */
        movq    $1, %r8
        movq    %r10, %r9
        subq    $1, %r9
        cmpq    $4, %r9
        jb      .Lt2

        movq    %r9, %rax
        andq    $-4, %rax
        addq    $1, %rax
.Lv2:
        vmovupd -8(%r12,%r8,8), %ymm0
        vmovupd (%r12,%r8,8), %ymm1
        vmovupd 8(%r12,%r8,8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r8,8)
        addq    $4, %r8
        cmpq    %rax, %r8
        jb      .Lv2
.Lt2:
        cmpq    %r10, %r8
        jae     .Lnext_t
.Ls2:
        vmovsd  -8(%r12,%r8,8), %xmm0
        vaddsd  (%r12,%r8,8), %xmm0, %xmm0
        vaddsd  8(%r12,%r8,8), %xmm0, %xmm0
        vdivsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r8,8)
        addq    $1, %r8
        cmpq    %r10, %r8
        jb      .Ls2

.Lnext_t:
        subq    $1, %rbx
        jnz     .Ltstep

        vzeroupper
        popq    %r12
        popq    %rbx
.Lret:
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.LC_three:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
