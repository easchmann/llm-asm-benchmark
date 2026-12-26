/* jacobi1d.s — Jacobi 1D stencil, GNU assembler, AT&T syntax, System V x86-64 */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* PHASE src, dst:
   computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for i = 1 .. n-2.
   %rsi = n, %ymm4 = broadcasted 3.0 constant.
   Uses: %r8 (index i), %r9 (limit), %ymm0-%ymm2 (data). */
.macro PHASE src, dst
    mov     $1, %r8
    /* Vector loop: process i, i+1, i+2, i+3 while i+3 <= n-2  (i <= n-5) */
    lea     -5(%rsi), %r9
.Lvec\@:
    cmp     %r9, %r8
    jg      .Lscl_setup\@
    vmovupd -8(\src,%r8,8), %ymm0          /* src[i-1 .. i+2] */
    vmovupd  (\src,%r8,8), %ymm1           /* src[i   .. i+3] */
    vmovupd  8(\src,%r8,8), %ymm2          /* src[i+1 .. i+4] */
    vaddpd  %ymm0, %ymm1, %ymm1            /* src[i-1] + src[i] */
    vaddpd  %ymm2, %ymm1, %ymm1            /* + src[i+1] */
    vdivpd  %ymm4, %ymm1, %ymm1            /* / 3.0 */
    vmovupd %ymm1, (\dst,%r8,8)            /* dst[i .. i+3] */
    add     $4, %r8
    jmp     .Lvec\@
.Lscl_setup\@:
    /* Scalar remainder loop: i <= n-2 */
    lea     -2(%rsi), %r9
.Lscl\@:
    cmp     %r9, %r8
    jg      .Lphase_done\@
    vmovsd  -8(\src,%r8,8), %xmm0          /* src[i-1] */
    vaddsd  (\src,%r8,8), %xmm0, %xmm0     /* + src[i] */
    vaddsd  8(\src,%r8,8), %xmm0, %xmm0    /* + src[i+1] */
    vdivsd  %xmm4, %xmm0, %xmm0            /* / 3.0 */
    vmovsd  %xmm0, (\dst,%r8,8)            /* dst[i] */
    inc     %r8
    jmp     .Lscl\@
.Lphase_done\@:
.endm

/* void jacobi1d(long tsteps, long n, double *A, double *B)
   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
jacobi1d:
    vbroadcastsd const3(%rip), %ymm4       /* ymm4 = {3.0,...,3.0} */

.Ltimestep:
    /* B[i] <- (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2 */
    PHASE   %rdx, %rcx
    /* A[i] <- (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2 */
    PHASE   %rcx, %rdx
    dec     %rdi
    jnz     .Ltimestep

    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
const3:
    .double 3.0
