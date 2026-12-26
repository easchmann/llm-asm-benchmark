.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* System V AMD64 calling convention:
     *   rdi = n (size of sorted array)
     *   rsi = sorted (pointer to sorted array of long)
     *   rdx = q (number of keys)
     *   rcx = keys (pointer to keys array)
     *   r8  = idx (pointer to output array)
     *
     * Register usage:
     *   rdi = n (constant)
     *   rsi = sorted base (constant)
     *   rdx = q counter
     *   rcx = keys pointer (advancing)
     *   r8  = idx pointer (advancing)
     *   r10 = current key
     *   r11 = lo
     *   rax = hi
     *   r9  = mid
     *   r12 = sorted[mid] (callee-saved, preserved)
     */

    pushq %r12              /* preserve callee-saved r12 */

    testq %rdx, %rdx        /* if q == 0, return */
    je .Lreturn

.Louter_loop:
    /* Load current key */
    movq (%rcx), %r10       /* r10 = keys[t] */

    /* Initialize binary search: lo = 0, hi = n */
    xorq %r11, %r11         /* lo = 0 */
    movq %rdi, %rax         /* hi = n */

.Lbinary_search:
    /* while (lo < hi) */
    cmpq %rax, %r11
    jge .Lsearch_done

    /* mid = lo + (hi - lo) / 2 */
    movq %rax, %r9
    subq %r11, %r9          /* r9 = hi - lo */
    shrq $1, %r9            /* r9 = (hi - lo) / 2 */
    addq %r11, %r9          /* r9 = mid */

    /* Load sorted[mid] into r12 (preserves lo in r11) */
    movq (%rsi, %r9, 8), %r12  /* r12 = sorted[mid] */

    /* Compare sorted[mid] (r12) with key (r10), signed */
    cmpq %r10, %r12
    jl .Lmove_lo           /* if sorted[mid] < key */

    /* else hi = mid */
    movq %r9, %rax         /* hi = mid */
    jmp .Lbinary_search

.Lmove_lo:
    /* lo = mid + 1 */
    leaq 1(%r9), %r11      /* lo = mid + 1 */
    jmp .Lbinary_search

.Lsearch_done:
    /* Store result lo (r11) to idx[t] */
    movq %r11, (%r8)

    /* Advance pointers and decrement count */
    addq $8, %rcx          /* keys++ */
    addq $8, %r8           /* idx++ */
    decq %rdx              /* q-- */
    jne .Louter_loop       /* loop if more keys */

.Lreturn:
    popq %r12              /* restore callee-saved r12 */
    ret

.size lower_bound, .-lower_bound
