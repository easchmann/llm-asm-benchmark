/* scal: void scal(long n, double a, double *x)
 *
 *   x[i] <- a * x[i]   for i = 0 .. n-1   (n >= 1)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = x, xmm0 = a
 * Leaf function: no calls, no stack use, no callee-saved registers touched.
 *
 * Strategy: AVX 256-bit loop over floor(n/4)*4 elements
 *           (vmovupd/vmulpd, pointer advanced 32 bytes per iteration),
 *           then a scalar VEX loop (vmovsd/vmulsd) for the remaining
 *           n & 3 elements (0..3 iterations), vzeroupper, ret.
 */
    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    /* ymm0 = [a, a, a, a] (AVX2 broadcast; ymm0 stays loop-invariant,
       and xmm0's low lane remains the scalar a) */
    vbroadcastsd    %xmm0, %ymm0

    /* r8  = n & -4                 (element count covered by vectors) */
    movq            %rdi, %r8
    andq            $-4, %r8
    /* rdx = x + r8*8               (end pointer of vector region) */
    leaq            (%rsi,%r8,8), %rdx
    /* rcx = x + n*8                (end pointer of whole array) */
    leaq            (%rsi,%rdi,8), %rcx

    /* skip the vector loop if fewer than 4 elements */
    cmpq            %rdx, %rsi
    je              .Ltail_check

    /* main loop: 4 doubles (32 bytes) per iteration */
    .p2align 4
.Lvec:
    vmovupd         (%rsi), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi)
    addq            $32, %rsi
    cmpq            %rdx, %rsi
    jne             .Lvec

.Ltail_check:
    /* skip the remainder loop if n was a multiple of 4 */
    cmpq            %rcx, %rsi
    je              .Ldone

    /* remainder loop: 1 double (8 bytes) per iteration, at most 3 runs */
.Lscalar:
    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rsi)
    addq            $8, %rsi
    cmpq            %rcx, %rsi
    jne             .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
