# prefix_sum(long n, const long *a, long *out)
# Computes inclusive prefix sums: out[i] = a[0] + a[1] + ... + a[i]
#
# System V AMD64 ABI:
#   rdi = n (>= 1)
#   rsi = a
#   rdx = out
#
# Strategy: process 4 elements at a time with AVX2 (in-vector prefix via
# log2(4) = 2 shuffled + adds, per-block carry propagation in a scalar
# register), then finish any remainder with a scalar loop.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    /* Zero vector for lane masking */
    vpxor   %xmm2, %xmm2, %xmm2         /* ymm2 = 0 */

    xorl    %ecx, %ecx                  /* i = 0 */
    xorl    %r8d, %r8d                  /* carry = running total = 0 */

    /* ---------------- vector main loop: while (n - i) >= 4 -------- */
.Lvec_loop:
    movq    %rdi, %rax
    subq    %rcx, %rax                  /* rax = n - i */
    cmpq    $4, %rax
    jb      .Ltail

    vmovdqu (%rsi,%rcx,8), %ymm0        /* ymm0 = a[i..i+3] */

    /* In-vector inclusive prefix sum (Hillis-Steele, 2 steps) */

    /* step 1: r[i] += r[i-1] */
    vppermq $0x90, %ymm0, %ymm1         /* ymm1 = (v0, v0, v1, v2) */
    vpblendd $0x03, %ymm2, %ymm1, %ymm1 /* lane0 -> 0            */
    vpaddq  %ymm1, %ymm0, %ymm0         /* r = (v0, v0+v1, v1+v2, v2+v3) */

    /* step 2: r[i] += r[i-2] */
    vppermq $0x44, %ymm0, %ymm1         /* ymm1 = (r0, r1, r0, r1) */
    vpblendd $0x0F, %ymm2, %ymm1, %ymm1 /* lanes 0,1 -> 0        */
    vpaddq  %ymm1, %ymm0, %ymm0         /* r = full block prefix */

    /* add carry from previous blocks (broadcast) */
    vmovq   %r8, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq  %ymm3, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)        /* store out[i..i+3] */

    /* new carry = old carry + block total = last lane */
    vextracti128 $1, %ymm0, %xmm4
    vpextrq $1, %xmm4, %r8

    addq    $4, %rcx
    jmp     .Lvec_loop

    /* ---------------- scalar tail: while (i < n) ------------------- */
.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone

    addq    (%rsi,%rcx,8), %r8          /* carry += a[i] */
    movq    %r8, (%rdx,%rcx,8)          /* out[i] = carry */
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
