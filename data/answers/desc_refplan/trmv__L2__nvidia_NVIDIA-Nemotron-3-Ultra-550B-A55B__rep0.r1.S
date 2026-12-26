/* trmv.S -- lower triangular matrix-vector multiplication (y = L*x)
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX (256-bit) instructions. No AVX-512.
 */

.code64
.text
.globl trmv
.type trmv, @function
trmv:
        /* Registers on entry (System V AMD64 ABI):
         *   %rdi = n (long)
         *   %rsi = L (const double *)
         *   %rdx = x (const double *)
         *   %rcx = y (double *)
         *
         * Caller-saved registers used:
         *   %rax  = row stride (8*n)
         *   %r8   = row index i
         *   %r9   = column index j
         *   %r10  = i+1  (valid elements in current row)
         *   %r11  = (i+1) & -4  (vector loop bound)
         *   %ymm0 = vector accumulator (4 partial sums)
         *   %ymm1 = temporary vector
         *   %xmm0 = scalar accumulator after reduction
         *   %xmm1 = temporary scalar product
         */

        /* Compute row stride = 8 * n */
        movq    %rdi, %rax
        shlq    $3, %rax                  /* %rax = 8*n */

        xorq    %r8, %r8                  /* i = 0 */

.outer_loop:
        cmpq    %rdi, %r8                 /* if i >= n, done */
        jge     .end_outer

        /* %r10 = i + 1 */
        leaq    1(%r8), %r10

        /* %r11 = (i + 1) & -4  (largest multiple of 4 <= i+1) */
        movq    %r10, %r11
        andq    $-4, %r11

        /* Clear vector accumulator */
        vxorpd  %ymm0, %ymm0, %ymm0

        xorq    %r9, %r9                  /* j = 0 */

        /* Vector loop: process 4 elements per iteration while j < r11 */
        cmpq    %r11, %r9
        jge     .vector_done

.vector_loop:
        vmovupd (%rsi, %r9, 8), %ymm1     /* load L[i, j..j+3] */
        vmulpd  (%rdx, %r9, 8), %ymm1, %ymm1  /* multiply by x[j..j+3] */
        vaddpd  %ymm1, %ymm0, %ymm0       /* accumulate */
        addq    $4, %r9
        cmpq    %r11, %r9
        jl      .vector_loop

.vector_done:
        /* Reduce %ymm0 (4 partial sums) to a single scalar in %xmm0 */
        vextractf128 $1, %ymm0, %xmm1     /* high 128 bits */
        vaddpd  %xmm1, %xmm0, %xmm0       /* add low and high halves */
        vhaddpd %xmm0, %xmm0, %xmm0       /* horizontal add -> sum in low 64 bits */

        /* Scalar loop for remaining elements (j from r9 to i) */
        cmpq    %r10, %r9
        jge     .scalar_done

.scalar_loop:
        movsd   (%rsi, %r9, 8), %xmm1     /* L[i, j] */
        mulsd   (%rdx, %r9, 8), %xmm1     /* * x[j] */
        addsd   %xmm1, %xmm0              /* accumulate */
        incq    %r9
        cmpq    %r10, %r9
        jl      .scalar_loop

.scalar_done:
        /* Store y[i] = sum */
        movsd   %xmm0, (%rcx, %r8, 8)

        /* Advance to next row */
        incq    %r8
        addq    %rax, %rsi                /* %rsi += 8*n (next row) */
        jmp     .outer_loop

.end_outer:
        vzeroupper                        /* clean up AVX state */
        ret

.size trmv, .-trmv
