.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    /* System V AMD64 ABI:
     *   rdi = n (preserved)
     *   rsi = sorted (constant)
     *   rdx = q (counter)
     *   rcx = keys pointer (advances)
     *   r8  = idx pointer (advances)
     * Register assignment inside the loops:
     *   rdi = n (constant)
     *   rsi = sorted (constant)
     *   rdx = remaining key count
     *   rcx = current key pointer
     *   r8  = current idx pointer
     *   r9  = hi (current upper bound)
     *   r10 = current key value
     *   r11 = lo (current lower bound)
     *   r12 = mid (callee-saved, saved at entry)
     *   rax = sorted[mid] (temporary)
     */

    pushq   %r12            /* save callee-saved register */

    testq   %rdx, %rdx
    jle     .Lreturn        /* q <= 0: nothing to do (spec says q>=1) */

.Louter_loop:
    movq    (%rcx), %r10    /* r10 = *keys (current key) */
    xorq    %r11, %r11      /* lo = 0 */
    movq    %rdi, %r9       /* hi = n */

.Linner_loop:
    cmpq    %r11, %r9       /* compare lo and hi */
    jle     .Lstore_result  /* if lo >= hi, exit binary search */

    /* mid = (lo + hi) >> 1 (logical shift, indices are non-negative) */
    leaq    (%r11,%r9), %r12  /* r12 = lo + hi */
    shrq    $1, %r12          /* r12 = mid */

    /* Load sorted[mid] */
    movq    (%rsi,%r12,8), %rax   /* rax = sorted[mid] */

    /* Signed comparison: sorted[mid] < key ? */
    cmpq    %r10, %rax
    jl      .Lless            /* if sorted[mid] < key, move lo up */

    /* else: sorted[mid] >= key, move hi down to mid */
    movq    %r12, %r9         /* hi = mid */
    jmp     .Linner_loop

.Lless:
    /* sorted[mid] < key: move lo up to mid+1 */
    leaq    1(%r12), %r11     /* lo = mid + 1 */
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
    popq    %r12            /* restore callee-saved register */
    ret

.size lower_bound, .-lower_bound
