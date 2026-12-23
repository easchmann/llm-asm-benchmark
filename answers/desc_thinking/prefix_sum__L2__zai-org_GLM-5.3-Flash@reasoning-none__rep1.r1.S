/* call-id: 864722 */
/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Inclusive prefix sum of 64-bit signed integers:
 *     out[i] = a[0] + a[1] + ... + a[i],   i = 0 .. n-1
 * All additions wrap modulo 2^64 (two's complement).
 *
 * System V AMD64 ABI:  n -> %rdi,  a -> %rsi,  out -> %rdx
 * Returns void; only caller-saved registers are used; no stack, no calls.
 *
 * Algorithm (AVX2, 4 lanes (one 4x64 block) per iteration):
 *   Let x = [x0, x1, x2, x3].  The block scan is done in two steps,
 *   each a rotate + mask + add (masks preloaded from .rodata):
 *
 *     r = vpermq $0x93, x          -> [x3, x0, x1, x2]
 *     r = vpand    M1, r           -> [0,  x0, x1, x2]      M1 = [0,-1,-1,-1]
 *     y = x + r                    -> [x0, x0+x1, x1+x2, x2+x3]
 *
 *     s = vpermq $0x4E, y          -> [y2, y3, y0, y1]      (swap 128-bit halves)
 *     s = vpand    M2, s           -> [0,  0,  y0, y1]      M2 = [0, 0,-1,-1]
 *     z = y + s                    -> [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *
 *   The running sum "carry" of all elements before the current block is
 *   kept broadcast in %ymm1 (starts at 0), is added to z before storing,
 *   and is refreshed from the just-stored lane 3 with vpermq $0xFF.
 *   The final (n & 3) elements are finished with a small scalar loop;
 *   the carry leaves the vector domain via vmovq (lane 0 of %ymm1).
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* %rdi = n, %rsi = a, %rdx = out */

        movq    %rdi, %r9
        andq    $-4, %r9                /* elements covered by vector loop: n & ~3 */

        vmovdqu .Lm1(%rip), %ymm0       /* M1 = [0, -1, -1, -1] */
        vmovdqu .Lm2(%rip), %ymm8       /* M2 = [0, 0, -1, -1] */
        vpxor   %ymm1, %ymm1, %ymm1     /* carry before current block = 0 */

        xorl    %ecx, %ecx              /* %rcx = element index, advanced by 4 */
        testq   %r9, %r9
        je      .Lscalar                /* n < 4: scalar path only */

.Lvloop:
        vmovdqu (%rsi,%rcx,8), %ymm2    /* x = a[i .. i+3] */
        vpermq  $0x93, %ymm2, %ymm3     /* rotate:  [x3, x0, x1, x2] */
        vpand   %ymm0, %ymm3, %ymm3     /* zero lane 0: [0, x0, x1, x2] */
        vpaddq  %ymm3, %ymm2, %ymm4     /* y = [x0, x0+x1, x1+x2, x2+x3] */

        vpermq  $0x4E, %ymm4, %ymm3     /* swap halves: [y2, y3, y0, y1] */
        vpand   %ymm8, %ymm3, %ymm3     /* [0, 0, y0, y1] */
        vpaddq  %ymm3, %ymm4, %ymm3     /* z = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3] */

        vpaddq  %ymm1, %ymm3, %ymm3     /* add running carry -> out[i .. i+3] */
        vmovdqu %ymm3, (%rdx,%rcx,8)
        vpermq  $0xFF, %ymm3, %ymm1     /* carry = broadcast(out[i+3]) */

        addq    $4, %rcx
        cmpq    %r9, %rcx
        jne     .Lvloop

.Lscalar:                               /* %rcx == %r9 == (n & ~3) on both entry paths */
        leaq    (%rsi,%rcx,8), %rsi     /* a   += (n & ~3) elements */
        leaq    (%rdx,%rcx,8), %rdx     /* out += (n & ~3) elements */
        vmovq   %xmm1, %rax             /* running carry out of the vector domain */
        movl    %edi, %ecx
        andl    $3, %ecx                /* leftover element count, 0..3 */
        testl   %ecx, %ecx
        je      .Ldone
.Ltail:
        addq    (%rsi), %rax            /* carry += a[i] */
        movq    %rax, (%rdx)            /* out[i] = carry */
        addq    $8, %rsi
        addq    $8, %rdx
        decl    %ecx
        jne     .Ltail
.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .p2align 4
.Lm1:
        .quad 0, -1, -1, -1
.Lm2:
        .quad 0, 0, -1, -1

        .section .note.GNU-stack,"",@progbits
