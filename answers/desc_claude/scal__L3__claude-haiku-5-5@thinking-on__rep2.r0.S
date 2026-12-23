/* void scal(long n, double a, double *x)
 *
 * Multiplies x[0..n-1] by a, in place.
 *
 * System V AMD64 ABI on entry:
 *   rdi = n   (long)
 *   xmm0 = a  (double)
 *   rsi = x   (double *)
 *
 * Uses AVX (vbroadcastsd is AVX2, which is permitted). No AVX-512.
 */

    .text
    .globl scal
    .type  scal, @function

scal:
    testq   %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Ldone

    xorl    %ecx, %ecx              # rcx = element index i
    vbroadcastsd %xmm0, %ymm1       # ymm1 = {a, a, a, a}

    # ---- Main loop: 8 doubles per iteration (two ymm vectors) ----
    movq    %rdi, %rax
    shrq    $3, %rax                # rax = n / 8 blocks
    jz      .Lcheck4

.Lloop8:
    vmovupd      (%rsi,%rcx,8), %ymm2
    vmovupd    32(%rsi,%rcx,8), %ymm3
    vmulpd       %ymm1, %ymm2, %ymm2
    vmulpd       %ymm1, %ymm3, %ymm3
    vmovupd      %ymm2, (%rsi,%rcx,8)
    vmovupd      %ymm3, 32(%rsi,%rcx,8)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lloop8

    # ---- Optional 4-element step, selected by bit 2 of n ----
.Lcheck4:
    testq   $4, %rdi
    jz      .Lscalar_check
    vmovupd      (%rsi,%rcx,8), %ymm2
    vmulpd       %ymm1, %ymm2, %ymm2
    vmovupd      %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx

    # ---- Scalar tail: at most 3 remaining elements ----
.Lscalar_check:
    cmpq    %rdi, %rcx
    jae     .Ldone_vec

.Lscalar:
    vmulsd       (%rsi,%rcx,8), %xmm0, %xmm2
    vmovsd       %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar

.Ldone_vec:
    vzeroupper                      # avoid AVX/SSE transition penalties
.Ldone:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
