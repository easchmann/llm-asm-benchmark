.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    /* System V AMD64 ABI:
     *   rdi = n
     *   rsi = sorted
     *   rdx = q
     *   rcx = keys
     *   r8  = idx
     * All are caller-saved. We use only caller-saved registers.
     * Register assignment inside the loops:
     *   rdi = hi (current upper bound)
     *   rsi = sorted (base pointer, constant)
     *   rdx = remaining key count (q)
     *   rcx = current key pointer (advances)
     *   r8  = current idx pointer (advances)
     *   r9  = mid
     *   r10 = current key value
     *   r11 = lo (current lower bound)
     *   rax = temporary for sorted[mid]
     */

    testq   %rdx, %rdx
    jle     .Lreturn          /* q <= 0: nothing to do (spec says q>=1) */

.Louter_loop:
    movq    (%rcx), %r10      /* r10 = *keys (current key) */
    xorq    %r11, %r11        /* lo = 0 */
    /* hi = n is already in rdi */

.Linner_loop:
    cmpq    %r11, %rdi        /* compare lo and hi */
    jle     .Lstore_result    /* if lo >= hi, exit binary search */

    /* mid = (lo + hi) >> 1 (logical shift, indices are non-negative) */
    leaq    (%r11,%rdi), %r9  /* r9 = lo + hi */
    shrq    $1, %r9           /* r9 = mid */

    /* Load sorted[mid] */
    movq    (%rsi,%r9,8), %rax

    /* Signed comparison: sorted[mid] < key ? */
    cmpq    %r10, %rax
    jl      .Lless            /* if sorted[mid] < key, move lo up */

    /* else: sorted[mid] >= key, move hi down to mid */
    movq    %r9, %rdi         /* hi = mid */
    jmp     .Linner_loop

.Lless:
    /* sorted[mid] < key: move lo up to mid+1 */
    leaq    1(%r9), %r11      /* lo = mid + 1 */
    jmp     .Linner_loop

.Lstore_result:
    /* Store lo (in r11) to idx */
    movq    %r11, (%r8)

    /* Advance to next key and idx */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jne     .Louter_loop

.Lreturn:
    ret

.size lower_bound, .-lower_bound
