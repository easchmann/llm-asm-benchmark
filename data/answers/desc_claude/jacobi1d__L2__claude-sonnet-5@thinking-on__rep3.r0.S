/* jacobi1d.S
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Args (SysV AMD64):
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .section .rodata
    .align 32
.LC_third:
    .double 0.333333333333333314829616256247

    .text
    .globl jacobi1d
    .type jacobi1d,@function

/*
 * STENCIL_PASS srcbase, dstbase
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3   for i = 1 .. count
 * where count = r9 (number of interior points, n-2), and srcbase/dstbase
 * are the base pointers (index 0) of the source/destination arrays.
 *
 * Clobbers: rdi, rsi, rdx, xmm0, xmm1, xmm2, ymm0, ymm1, ymm2
 * Uses ymm3 (broadcast 1/3) as a constant, r9 (count) as input (not modified).
 */
    .macro STENCIL_PASS srcbase, dstbase
    leaq 8(\srcbase), %rdi      /* pointer to index 1 of src */
    leaq 8(\dstbase), %rsi      /* pointer to index 1 of dst */
    movq %r9, %rdx              /* remaining count, local copy */

.Lvec\@:
    cmpq $4, %rdx
    jl   .Lscalar\@

    vmovupd -8(%rdi), %ymm0     /* src[i-1 .. i+2] */
    vmovupd   (%rdi), %ymm1     /* src[i   .. i+3] */
    vmovupd  8(%rdi), %ymm2     /* src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

    addq $32, %rdi
    addq $32, %rsi
    subq $4, %rdx
    jmp  .Lvec\@

.Lscalar\@:
    testq %rdx, %rdx
    jz   .Ldone\@

.Lsloop\@:
    vmovsd -8(%rdi), %xmm0
    vmovsd   (%rdi), %xmm1
    vmovsd  8(%rdi), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    addq $8, %rdi
    addq $8, %rsi
    decq %rdx
    jnz  .Lsloop\@

.Ldone\@:
    .endm

jacobi1d:
    /* Save inputs into registers that won't be touched by STENCIL_PASS */
    movq %rdi, %r8            /* r8  = tsteps */
    leaq -2(%rsi), %r9        /* r9  = count = n - 2 (n >= 3 => count >= 1) */
    movq %rdx, %r10           /* r10 = A base pointer (constant) */
    movq %rcx, %r11           /* r11 = B base pointer (constant) */

    vbroadcastsd .LC_third(%rip), %ymm3   /* ymm3 = {1/3, 1/3, 1/3, 1/3} */

.Louter:
    /* Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 */
    STENCIL_PASS %r10, %r11

    /* Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 */
    STENCIL_PASS %r11, %r10

    decq %r8
    jnz .Louter

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
