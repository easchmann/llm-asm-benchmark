/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y = L x, where L is an n x n lower triangular matrix stored
 * row-major (element (i,j) at index i*n + j). Entries above the diagonal
 * are never loaded, so their contents do not matter:
 *
 *     y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * Strategy: one dot product per output element. Row i of L is scanned
 * (contiguous memory) and multiplied elementwise with x[0..i]. The
 * per-row unrolled vector loop handles 8 doubles per iteration with two
 * independent accumulators, a second vector loop handles 4 doubles per
 * iteration, and a scalar tail handles the remaining 0..3 elements.
 *
 * System V AMD64 args:  n = %rdi, L = %rsi, x = %rdx, y = %rcx.
 * Only caller-saved registers are used, so there is no prologue.
 *
 * Register roles:
 *   %rdi : n, later reused as row counter (counts down)
 *   %rsi : L, later the exclusive end of the valid (j <= i) part of the row
 *   %rdx : x, kept as the x base pointer
 *   %rcx : current output slot y + i
 *   %r8  : current row base = L + i*(8*n)
 *   %r9  : 8*n (row stride in bytes)
 *   %r10 : scan pointer inside the current row
 *   %r11 : matching scan pointer inside x
 *   %rax : vector-loop bound scratch
 *   %ymm0/%ymm3         vector accumulators
 *   %xmm0..%xmm5        reduction and scalar tail
 */

        .text
        .p2align 4
        .globl trmv
        .type trmv, @function
trmv:
        test %rdi, %rdi          /* defensive: n == 0 -> nothing to do */
        jz .Lret
        mov %rdi, %r9
        shl $3, %r9              /* %r9 = 8*n bytes per row */
        mov %rsi, %r8            /* %r8 = current row base (row 0 starts at L) */
        lea 8(%r8), %rsi         /* row 0 has 1 valid element: end = L + 8 */

        .p2align 4
.Lrow:                          /* %r8 row start, %rsi row valid end,
                                   %rcx matching y slot */
        lea -64(%rsi), %rax     /* last start address of a full 64-byte chunk */
        mov %r8, %r10
        mov %rdx, %r11
        vxorpd %ymm0, %ymm0, %ymm0
        vxorpd %ymm3, %ymm3, %ymm3

        .p2align 4
.Lvec8:                         /* 8 doubles per iteration */
        cmp %rax, %r10
        ja .Lvec4
        vmovupd (%r10), %ymm1
        vmovupd 32(%r10), %ymm2
        vmovupd (%r11), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd %ymm4, %ymm1, %ymm1      /* row chunk * x chunk */
        vmulpd %ymm5, %ymm2, %ymm2
        vaddpd %ymm1, %ymm0, %ymm0
        vaddpd %ymm2, %ymm3, %ymm3
        add $64, %r10
        add $64, %r11
        jmp .Lvec8

.Lvec4:
        lea -32(%rsi), %rax     /* last start address of a full 32-byte chunk */

        .p2align 4
.Lvec4_loop:                    /* 4 doubles per iteration */
        cmp %rax, %r10
        ja .Ltail
        vmovupd (%r10), %ymm1
        vmovupd (%r11), %ymm4
        vmulpd %ymm4, %ymm1, %ymm1
        vaddpd %ymm1, %ymm0, %ymm0
        add $32, %r10
        add $32, %r11
        jmp .Lvec4_loop

.Ltail:
        vaddpd %ymm3, %ymm0, %ymm0      /* merge the two vector accumulators */
        vextractf128 $0x1, %ymm0, %xmm1
        vaddpd %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal sum -> lane 0 */
        vxorpd %xmm2, %xmm2, %xmm2      /* scalar tail accumulator */

        .p2align 4
.Ltail_loop:                    /* remaining 0..3 doubles, one at a time */
        cmp %rsi, %r10
        jae .Ltail_done
        vmovsd (%r10), %xmm1
        vmovsd (%r11), %xmm4
        vmulsd %xmm4, %xmm1, %xmm1
        vaddsd %xmm1, %xmm2, %xmm2
        add $8, %r10
        add $8, %r11
        jmp .Ltail_loop
.Ltail_done:
        vaddsd %xmm2, %xmm0, %xmm0      /* add the scalar tail to the sum */
        vmovsd %xmm0, (%rcx)            /* store y[i] */

        add $8, %rcx            /* next output element */
        add %r9, %r8            /* next row base: += 8*n */
        add %r9, %rsi           /* next row valid end: += 8*n ... */
        add $8, %rsi            /* ... + 8, since each row has one more element */
        dec %rdi
        jnz .Lrow
.Lret:
        ret
        .size trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
