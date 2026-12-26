/* lower_bound.S - x86-64 implementation of lower_bound
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each key in keys[0..q-1], finds the first index i in [0, n] such that
 * i == n or sorted[i] >= key, and stores it in idx.
 */
.section .text
.global lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    /* Prologue: save callee-saved register rbx (used for key) */
    pushq   %rbx

    /* Registers:
     *  rdi = n (constant)
     *  rsi = sorted (constant)
     *  rdx = q (remaining keys count)
     *  rcx = keys pointer (advances)
     *  r8  = idx pointer (advances)
     *  rbx = current key
     *  r11 = lo
     *  rax = hi
     *  r9  = mid
     *  r10 = sorted[mid] value
     */

.Louter_loop:
    /* Check if any keys remain */
    testq   %rdx, %rdx
    jz      .Ldone

    /* Load current key into rbx */
    movq    (%rcx), %rbx

    /* Initialize binary search bounds: lo = 0, hi = n */
    xorq    %r11, %r11          /* lo = 0 */
    movq    %rdi, %rax          /* hi = n */

.Linner_loop:
    /* while (lo < hi) */
    cmpq    %rax, %r11
    jae     .Lstore_result      /* if (lo >= hi) break */

    /* mid = (lo + hi) >> 1 (unsigned average, no overflow since lo+hi < 2^64) */
    movq    %r11, %r9
    addq    %rax, %r9
    shrq    $1, %r9

    /* Load sorted[mid] */
    movq    (%rsi, %r9, 8), %r10

    /* Compare sorted[mid] < key (signed) */
    cmpq    %rbx, %r10
    jl      .Lupdate_lo         /* if (sorted[mid] < key) lo = mid + 1 */

    /* else hi = mid */
    movq    %r9, %rax
    jmp     .Linner_loop

.Lupdate_lo:
    /* lo = mid + 1 */
    leaq    1(%r9), %r11
    jmp     .Linner_loop

.Lstore_result:
    /* Store lo into idx */
    movq    %r11, (%r8)

    /* Advance pointers and decrement count */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jmp     .Louter_loop

.Ldone:
    /* Epilogue */
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
