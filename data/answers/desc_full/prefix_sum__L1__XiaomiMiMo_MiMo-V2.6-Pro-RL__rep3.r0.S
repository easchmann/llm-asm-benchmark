/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * Inclusive prefix sum over 64-bit signed values (arithmetic wraps in
 * two's complement, which is what the hardware add produces).
 *
 * System V AMD64 ABI:  n -> %rdi,  a -> %rsi,  out -> %rdx
 *
 * Algorithm
 * ---------
 * At most 3 leading elements (n & 3) are done with a scalar accumulator in
 * %rax.  The rest is processed 4 elements at a time with AVX2.
 *
 * For a block v = [v0,v1,v2,v3] we first build the local prefix
 *
 *      p = [v0, v0+v1, (v0+v1)+v2, v0+v1+v2+v3]
 *
 * out of shuffles and adds (the cross-128-lane carry is provided by
 * vpermq + vpblendd), then add the scalar running total s, which is kept
 * broadcast in %ymm0, to every lane and store the result.  Finally the
 * lane-3 value of p (the block total) is broadcast and added into %ymm0.
 *
 * The carry chain between blocks therefore contains exactly one integer
 * add per four elements and never blocks the load/store pipeline; the
 * block total needed for the update comes straight from the load stream.
 *
 * No calls, no stack usage, no callee-saved registers are touched.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 5
prefix_sum:
        testq   %rdi, %rdi
        jle     .Lreturn

        /* ---- scalar head: n & 3 elements ------------------------------ */
        movq    %rdi, %rcx
        andq    $3, %rcx                /* h = n & 3                     */
        subq    %rcx, %rdi              /* n - h  (multiple of 4)        */
        shrq    $2, %rdi                /* number of 4-element blocks    */

        xorl    %eax, %eax              /* running sum (head) = 0        */
        testq   %rcx, %rcx
        je      .Lhead_done
.Lhead:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lhead
.Lhead_done:

        testq   %rdi, %rdi
        je      .Lreturn

        /* %ymm0: all lanes = running total  s ;  %ymm4: zero (blend base) */
        vpxor          %ymm4, %ymm4, %ymm4
        vmovq          %rax, %xmm5
        vpbroadcastq   %xmm5, %ymm0

        cmpq    $4, %rdi
        jb      .Lvec1

        .p2align 5
.Lvec4:
        /* ---------------- block 0 ---------------- */
        vmovdqu  0(%rsi), %ymm1          /* v  = [v0, v1, v2, v3]        */
        vpslldq  $8, %ymm1, %ymm2        /* t  = [0, v0, 0, v2]          */
        vpaddq   %ymm2, %ymm1, %ymm3     /* q  = [v0, v0+v1, v2, v2+v3]  */
        vpermq   $0x55, %ymm3, %ymm5     /* q1 broadcast: [q1, q1, q1, q1] */
        vpblendd $0xF0, %ymm5, %ymm4, %ymm5 /* c = [0, 0, q1, q1]        */
        vpaddq   %ymm5, %ymm3, %ymm3     /* p  = local prefix            */
        vpaddq   %ymm3, %ymm0, %ymm1     /* out = p + s                  */
        vmovdqu  %ymm1, 0(%rdx)
        vpermq   $0xFF, %ymm3, %ymm5     /* block total broadcast        */
        vpaddq   %ymm5, %ymm0, %ymm0     /* s += block total             */

        /* ---------------- block 1 ---------------- */
        vmovdqu  32(%rsi), %ymm1
        vpslldq  $8, %ymm1, %ymm2
        vpaddq   %ymm2, %ymm1, %ymm3
        vpermq   $0x55, %ymm3, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm5
        vpaddq   %ymm5, %ymm3, %ymm3
        vpaddq   %ymm3, %ymm0, %ymm1
        vmovdqu  %ymm1, 32(%rdx)
        vpermq   $0xFF, %ymm3, %ymm5
        vpaddq   %ymm5, %ymm0, %ymm0

        /* ---------------- block 2 ---------------- */
        vmovdqu  64(%rsi), %ymm1
        vpslldq  $8, %ymm1, %ymm2
        vpaddq   %ymm2, %ymm1, %ymm3
        vpermq   $0x55, %ymm3, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm5
        vpaddq   %ymm5, %ymm3, %ymm3
        vpaddq   %ymm3, %ymm0, %ymm1
        vmovdqu  %ymm1, 64(%rdx)
        vpermq   $0xFF, %ymm3, %ymm5
        vpaddq   %ymm5, %ymm0, %ymm0

        /* ---------------- block 3 ---------------- */
        vmovdqu  96(%rsi), %ymm1
        vpslldq  $8, %ymm1, %ymm2
        vpaddq   %ymm2, %ymm1, %ymm3
        vpermq   $0x55, %ymm3, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm5
        vpaddq   %ymm5, %ymm3, %ymm3
        vpaddq   %ymm3, %ymm0, %ymm1
        vmovdqu  %ymm1, 96(%rdx)
        vpermq   $0xFF, %ymm3, %ymm5
        vpaddq   %ymm5, %ymm0, %ymm0

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec4

        testq   %rdi, %rdi
        je      .Ldone

        .p2align 5
.Lvec1:
        vmovdqu  (%rsi), %ymm1
        vpslldq  $8, %ymm1, %ymm2
        vpaddq   %ymm2, %ymm1, %ymm3
        vpermq   $0x55, %ymm3, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm5
        vpaddq   %ymm5, %ymm3, %ymm3
        vpaddq   %ymm3, %ymm0, %ymm1
        vmovdqu  %ymm1, (%rdx)
        vpermq   $0xFF, %ymm3, %ymm5
        vpaddq   %ymm5, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rdi
        jnz     .Lvec1

.Ldone:
        vzeroupper
.Lreturn:
        ret
        .size   prefix_sum, .-prefix_sum
