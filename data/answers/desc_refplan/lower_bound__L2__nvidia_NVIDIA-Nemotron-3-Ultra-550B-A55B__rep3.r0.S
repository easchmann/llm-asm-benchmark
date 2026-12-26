.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Arguments (System V AMD64):
     *   rdi = n (size of sorted)
     *   rsi = sorted (base pointer)
     *   rdx = q (number of keys)
     *   rcx = keys (base pointer)
     *   r8  = idx (output base pointer)
     *
     * Register assignment:
     *   rax = hi
     *   r11 = lo
     *   r9  = mid
     *   r10 = current key
     *   rdi = temporary for sorted[mid] (free after loading n)
     *   rsi, rcx, r8, rdx used as pointers/counters, updated in place.
     */

    movq    %rdi, %rax        /* hi = n */
    xorq    %r11, %r11        /* lo = 0 */

.Louter:
    /* Load current key */
    movq    (%rcx), %r10      /* r10 = keys[t] */

.Linner:
    /* mid = (lo + hi) >> 1 */
    movq    %r11, %r9
    addq    %rax, %r9
    shrq    $1, %r9

    /* Load sorted[mid] */
    movq    (%rsi, %r9, 8), %rdi

    /* Compare sorted[mid] with key (signed) */
    cmpq    %r10, %rdi
    jl      .Lless            /* if sorted[mid] < key */

    /* sorted[mid] >= key: hi = mid */
    movq    %r9, %rax
    jmp     .Lcheck

.Lless:
    /* sorted[mid] < key: lo = mid + 1 */
    leaq    1(%r9), %r11

.Lcheck:
    /* Loop while lo < hi */
    cmpq    %rax, %r11
    jl      .Linner

    /* Store result lo into idx[t] */
    movq    %r11, (%r8)

    /* Advance to next key / output slot */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter

    ret

.size lower_bound, .-lower_bound
