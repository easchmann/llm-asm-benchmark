/* dot(n, x, y) = sum_{i=0}^{n-1} x[i] * y[i]
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 *   %rdi = n, %rsi = x, %rdx = y, result returned in %xmm0.
 * Uses AVX (256-bit) for the bulk of the work and a scalar loop for the tail.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        vpxor       %ymm0, %ymm0, %ymm0         /* vector accumulator = 0.0 */

        test        %rdi, %rdi
        jle         .Ldone                      /* defensive: n <= 0 -> 0.0 */

        mov         %rdi, %rax
        and         $-4, %rax                   /* rax = n & ~3 : vector end */
        xor         %ecx, %ecx                  /* rcx = i = 0 */

        /* ---- Vector part: 4 doubles (256 bits) per iteration ---- */
.Lvec:
        cmp         %rax, %rcx
        jge         .Lreduce
        vmovupd     (%rsi,%rcx,8), %ymm1        /* x[i..i+3] */
        vmulpd      (%rdx,%rcx,8), %ymm1, %ymm1 /* * y[i..i+3] */
        vaddpd      %ymm1, %ymm0, %ymm0         /* accumulate 4 partials */
        add         $4, %rcx
        jmp         .Lvec

        /* ---- Reduce the 4 partial sums into the low lane of xmm0 ---- */
.Lreduce:
        vextractf128 $1, %ymm0, %xmm1           /* upper 128 bits */
        vaddpd      %xmm1, %xmm0, %xmm0         /* [a+b, c+d, -, -] */
        vpermilpd   $1, %xmm0, %xmm1            /* swap the two lanes */
        vaddsd      %xmm1, %xmm0, %xmm0         /* total in low lane */

        /* ---- Scalar tail: i = n & ~3 .. n-1 ---- */
.Lscalar:
        cmp         %rdi, %rcx
        jge         .Ldone
        vmovsd      (%rsi,%rcx,8), %xmm1
        vmulsd      (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        add         $1, %rcx
        jmp         .Lscalar

.Ldone:
        vzeroupper                              /* keeps %xmm0 (the result) */
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
