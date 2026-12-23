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
     * Register assignment (all caller-saved):
     *   rdi = n (constant)
     *   rsi = sorted (constant)
     *   rcx = keys pointer (advances)
     *   rdx = remaining keys counter (decrements)
     *   r8  = idx pointer (advances)
     *   r10 = current key
     *   r11 = lo
     *   rax = hi
     *   r9  = mid
     */

.Louter:
    /* Load current key */
    movq    (%rcx), %r10          /* r10 = keys[t] */

    /* Initialize binary search bounds */
    xorq    %r11, %r11            /* lo = 0 */
    movq    %rdi, %rax            /* hi = n */

.Linner:
    /* mid = (lo + hi) >> 1 */
    movq    %r11, %r9
    addq    %rax, %r9
    shrq    $1, %r9

    /* Compare sorted[mid] with key (signed) */
    cmpq    %r10, (%rsi, %r9, 8)
    jl      .Lless                /* if sorted[mid] < key */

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
