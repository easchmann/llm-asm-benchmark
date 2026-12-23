/*
 * void prefix_sum(long n, const long *a, long *out)
 * out_i = sum_{j<=i} a_j (inclusive prefix sum), for 0 <= i < n.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX2 only. No AVX-512. No function calls. No stack frame.
 *
 * Inputs: rdi = n (n >= 1), rsi = a, rdx = out (a and out do not overlap).
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    /* rcx = number of full 4-element blocks = n >> 2 */
    movq    %rdi, %rcx
    shrq    $2, %rcx

    /* r8 = tail element count = n & 3 */
    movq    %rdi, %r8
    andl    $3, %r8d

    /* rax = scalar running carry (prefix sum of all fully processed elements) */
    xorl    %eax, %eax

    /* Main vector loop is skipped entirely when n < 4. */
    testq   %rcx, %rcx
    jz      .Ltail

.Lblock_loop:
    /* Load block a[i .. i+3] (unaligned 32-byte load) */
    vmovdqu (%rsi), %ymm0

    /* Broadcast carry c = sum of a[0 .. i-1] into all 64-bit lanes */
    vmovq   %rax, %xmm1
    vbroadcastsd %xmm1, %ymm2

    /* Block now holds: [c+a0, c+a1, c+a2, c+a3] */
    vpaddq  %ymm2, %ymm0, %ymm0

    /* In-register inclusive prefix scan across the four 64-bit lanes. */
    /* x0..x3 denote the current lane values. */
    vpermq  $0xA0, %ymm0, %ymm1          /* ymm1 = [x0, x0, x2, x2] */
    vpaddq  %ymm0, %ymm1, %ymm1          /* ymm1 = [2x0, x0+x1, 2x2, x2+x3] */
    vpblendd $0xCC, %ymm0, %ymm1, %ymm0  /* ymm0 = [x0, x0+x1, x2, x2+x3] */

    vpermq  $0x55, %ymm0, %ymm1          /* ymm1 = [s1, s1, s1, s1], s1 = x0+x1 */
    vpaddq  %ymm0, %ymm1, %ymm1          /* ymm1 = [x0+s1, 2*s1, s1+x2, s1+x3] */
    vpblendd $0xF0, %ymm0, %ymm1, %ymm0  /* ymm0 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3] */
                                         /* carry included => out_i .. out_i+3 */

    /* New carry = out_i+3 (last lane of the finished block) */
    vextracti128 $1, %ymm0, %xmm0        /* xmm0 = [out_i+2, out_i+3] */
    vpextrq $1, %xmm0, %rax              /* rax  = out_i+3 */

    /* Store the finished block (unaligned 32-byte store) */
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lblock_loop

.Ltail:
    /* Handle n mod 4 scalar elements, continuing from the carry in rax. */
    testl   %r8d, %r8d
    jz      .Ldone
.Ltail_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decl    %r8d
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, . - prefix_sum

    .section .note.GNU-stack,"",@progbits
