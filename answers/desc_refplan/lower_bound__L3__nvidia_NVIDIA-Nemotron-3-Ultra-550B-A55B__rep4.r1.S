/* lower_bound.S - x86-64 implementation of lower_bound */
/* System V AMD64 ABI, GNU assembler, AT&T syntax */

.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Arguments:
       rdi = n (number of elements in sorted)
       rsi = sorted (pointer to sorted array of long)
       rdx = q (number of keys)
       rcx = keys (pointer to keys array)
       r8  = idx  (pointer to output indices)
    */

    /* Outer loop over keys */
    test    %rdx, %rdx          /* q >= 1 by contract, but safe */
    jz      .Lreturn

.Louter_loop:
    mov     (%rcx), %r10        /* load current key into r10 */
    xor     %r11, %r11          /* lo = 0 */
    mov     %rdi, %rax          /* hi = n */

.Lbinary_search:
    cmp     %r11, %rax          /* while (lo < hi) */
    jle     .Lbin_done

    mov     %r11, %r9
    add     %rax, %r9           /* r9 = lo + hi */
    shr     %r9                 /* mid = (lo + hi) >> 1 (logical, indices non-negative) */

    cmp     %r10, (%rsi,%r9,8)  /* compare key with sorted[mid] (signed) */
    jl      .Lmove_lo           /* if sorted[mid] < key -> lo = mid + 1 */

    /* sorted[mid] >= key -> hi = mid */
    mov     %r9, %rax
    jmp     .Lbinary_search

.Lmove_lo:
    /* sorted[mid] < key -> lo = mid + 1 */
    lea     1(%r9), %r11
    jmp     .Lbinary_search

.Lbin_done:
    mov     %r11, (%r8)         /* store result (lo) */

    add     $8, %rcx            /* advance keys pointer */
    add     $8, %r8             /* advance idx pointer */
    dec     %rdx                /* decrement remaining key count */
    jnz     .Louter_loop

.Lreturn:
    ret

.size lower_bound, .-lower_bound
