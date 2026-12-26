    .section .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /*
     * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
     *
     * System V x86-64:
     * rdi = n
     * rsi = sorted
     * rdx = q
     * rcx = keys
     * r8  = idx
     */

    /*
     * We use the following registers:
     * r10 = current key
     * r11 = lo (binary search)
     * rax = hi (binary search)
     * r9  = mid (binary search)
     *
     * All registers used are caller-saved, so no need to save/restore.
     */

    /*
     * Outer loop: for each key
     * rdx = number of remaining keys
     * rcx = current key pointer
     * r8  = current idx pointer
     */

.Lkey_loop:
    /* Check if we've processed all keys */
    test    rdx, rdx
    jle     .Ldone

    /* Load current key into r10 */
    movq    r10, (rcx)

    /* Initialize binary search: lo = 0, hi = n */
    xorq    r11, r11          /* lo = 0 */
    movq    rax, rdi          /* hi = n */

.Lsearch_loop:
    /* while lo < hi */
    cmpq    r11, rax          /* compare lo with hi */
    jge     .Lsearch_done

    /* mid = (lo + hi) >> 1 */
    movq    r9, r11           /* r9 = lo */
    addq    r9, rax           /* r9 = lo + hi */
    shrq    r9, 1             /* r9 = mid = (lo + hi) / 2 */

    /* Load sorted[mid] */
    leaq    rax, (rsi, r9, 8) /* rax = &sorted[mid] */
    movq    rax, (rax)        /* rax = sorted[mid] */

    /* Compare sorted[mid] with key */
    cmpq    rax, r10          /* compare sorted[mid] with key */
    jge     .Lgo_left         /* if sorted[mid] >= key, go left */

    /* sorted[mid] < key, so lo = mid + 1 */
.Lgo_right:
    movq    r11, r9           /* lo = mid */
    addq    r11, 1            /* lo = mid + 1 */
    jmp     .Lsearch_loop

.Lgo_left:
    /* sorted[mid] >= key, so hi = mid */
    movq    rax, r9           /* hi = mid */
    jmp     .Lsearch_loop

.Lsearch_done:
    /* r11 = lo = lower_bound index */
    movq    (r8), r11         /* store result in idx */

    /* Advance to next key */
    addq    rcx, 8            /* next key */
    addq    r8, 8             /* next idx */
    decq    rdx               /* decrement remaining keys */
    jmp     .Lkey_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound
