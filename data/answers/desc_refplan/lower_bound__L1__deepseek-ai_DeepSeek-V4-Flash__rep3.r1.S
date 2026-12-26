.globl lower_bound
lower_bound:
    /* Registers:
     * rdi = n
     * rsi = sorted
     * rdx = q
     * rcx = keys
     * r8  = idx
     * r10 = current key
     * r11 = lo
     * rax = hi
     * r9  = mid
     * No callee-saved registers are used!
     */
    test %rdx, %rdx
    jz .Ldone

.Lkey_loop:
    /* Load next key */
    mov (%rcx), %r10

    /* Binary search setup */
    xor %r11d, %r11d        /* lo = 0 */
    mov %rdi, %rax          /* hi = n */

.Lsearch_loop:
    cmp %rax, %r11
    jae .Lfound             /* while (lo < hi) */

    /* mid = (lo + hi) >> 1 */
    lea (%r11,%rax), %r9
    shr %r9                 /* logical shift */

    /* Compare sorted[mid] with key directly from memory */
    cmp %r10, (%rsi,%r9,8)   /* compares sorted[mid] with key; flags set as result of (sorted[mid] - key) */
    jge .Lset_hi            /* if sorted[mid] >= key (signed), hi = mid */
    lea 1(%r9), %r11        /* else lo = mid + 1 */
    jmp .Lsearch_loop

.Lset_hi:
    mov %r9, %rax           /* hi = mid */
    jmp .Lsearch_loop

.Lfound:
    /* Store lo to idx */
    mov %r11, (%r8)

    /* Advance pointers and decrement counter */
    add $8, %rcx            /* keys++ */
    add $8, %r8             /* idx++ */
    dec %rdx
    jnz .Lkey_loop

.Ldone:
    ret
