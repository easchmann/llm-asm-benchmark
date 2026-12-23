/* prefix_sum(long n, const long *a, long *out)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI
 *   %rdi = n   (>= 1)
 *   %rsi = a   (read only,  n longs)
 *   %rdx = out (write only, n longs, no overlap with a)
 *
 * out[i] = a[0] + a[1] + ... + a[i]      for i = 0 .. n-1
 *
 * Implementation notes
 * --------------------
 * The prefix sum is one irreducible chain of dependent adds
 *     s <- s + a[i]
 * with an add latency of 1 cycle, so the inner loop runs at exactly one
 * element per cycle, which is the best achievable throughput (each element
 * also needs one load and one store).
 *
 * The loop is unrolled 8x so that the loads of the following group are
 * decoded long before their add (the OoO engine can then retire the loads
 * while the previous group's add chain is still executing), and so that the
 * branch/pointer overhead is amortised.  4 general-purpose registers
 * (%r9,%r10,%r11,%rcx) serve as load buffers and are freely re-used;
 * register renaming guarantees that re-loading them does not kill a value
 * that is still feeding an add.
 *
 * Non-multiple-of-8 tails are handled by a simple scalar loop.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        xorq    %rax, %rax              /* running sum = 0 */

        movq    %rdi, %r8
        andq    $-8, %r8                /* %r8  = 8 * (n / 8)  -> elements in blocks */
        subq    %r8, %rdi               /* %rdi = n % 8        -> tail elements      */

        testq   %r8, %r8
        je      .Ltail

        .p2align 4
.Lblock:
        /* help the hardware: bring in the next cache lines */
        prefetcht0 128(%rsi)
        prefetcht0 128(%rdx)

        /* ---- elements 0..3 of this block ---- */
        movq     0(%rsi), %r9
        movq     8(%rsi), %r10
        movq    16(%rsi), %r11
        movq    24(%rsi), %rcx

        addq    %r9, %rax
        movq    %rax,  0(%rdx)
        addq    %r10, %rax
        movq    %rax,  8(%rdx)
        addq    %r11, %rax
        movq    %rax, 16(%rdx)
        addq    %rcx, %rax
        movq    %rax, 24(%rdx)

        /* ---- elements 4..7 of this block ---- */
        movq    32(%rsi), %r9
        movq    40(%rsi), %r10
        movq    48(%rsi), %r11
        movq    56(%rsi), %rcx

        addq    %r9, %rax
        movq    %rax, 32(%rdx)
        addq    %r10, %rax
        movq    %rax, 40(%rdx)
        addq    %r11, %rax
        movq    %rax, 48(%rdx)
        addq    %rcx, %rax
        movq    %rax, 56(%rdx)

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %r8
        jne     .Lblock

        .p2align 4
.Ltail:
        testq   %rdi, %rdi
        je      .Ldone

.Ltailloop:
        addq    (%rsi), %rax            /* sum += a[i]   */
        movq    %rax, (%rdx)            /* out[i] = sum  */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Ltailloop

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
