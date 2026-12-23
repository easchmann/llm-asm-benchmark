/*
 * double nrm2(long n, const double *x);
 *
 * Computes sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2)
 *
 * System V AMD64 ABI:
 *   n  -> rdi
 *   x  -> rsi
 *   result -> xmm0
 *
 * Only caller-saved registers are touched, so nothing needs to be saved.
 * A vector (AVX, 256-bit) loop processes n & ~3 elements, the remaining
 * 0..3 elements are handled by a scalar loop.  No read past x[n-1].
 */

        .text
        .globl  nrm2
        .type   nrm2, @function

nrm2:
        vpxor   %ymm0, %ymm0, %ymm0          /* ymm0 = accumulator (4 squares) */

        movq    %rdi, %rax
        andq    $-4, %rax                    /* rax = n rounded down to a multiple of 4 */
        xorl    %ecx, %ecx                   /* i = 0 */

        testq   %rax, %rax
        jz      .Lscalar                     /* n < 4 -> nothing to vectorize */

        .p2align 4
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm1         /* ymm1 = x[i..i+3] (unaligned) */
        vmulpd  %ymm1, %ymm1, %ymm1          /* ymm1 = x * x               */
        vaddpd  %ymm1, %ymm0, %ymm0          /* accumulate                 */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec

        /* Reduce the four accumulator lanes into the low lane of xmm0. */
        vextractf128 $1, %ymm0, %xmm1        /* xmm1 = upper 128 bits      */
        vaddpd  %xmm1, %xmm0, %xmm0          /* xmm0 = [a0+a2, a1+a3]      */
        vunpckhpd %xmm0, %xmm0, %xmm1        /* xmm1[0] = a1+a3            */
        vaddsd  %xmm1, %xmm0, %xmm0          /* xmm0[0] = total sum        */

.Lscalar:
        /* Handle x[rax .. n-1] (and everything if n < 4). */
        cmpq    %rdi, %rcx
        jae     .Ldone

        .p2align 4
.Lsloop:
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jb      .Lsloop

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0          /* sqrt of the low lane       */
        vzeroupper                           /* leave a clean upper state  */
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
