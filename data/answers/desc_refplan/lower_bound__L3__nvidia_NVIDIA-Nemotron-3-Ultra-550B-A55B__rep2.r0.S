/* lower_bound.S - x86-64 implementation of lower_bound */
/* System V AMD64 calling convention:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */

.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Outer loop over keys */
.Louter:
    test    %rdx, %rdx          /* if q == 0, we are done */
    jz      .Lend

    mov     (%rcx), %r10        /* load current key */
    xor     %r11, %r11          /* lo = 0 */
    mov     %rdi, %rax          /* hi = n */

    /* Binary search inner loop */
.Linner:
    cmp     %r11, %rax          /* compare lo and hi */
    jge     .Lstore             /* if lo >= hi, exit inner loop */

    lea     (%r11,%rax), %r9    /* mid = lo + hi */
    shr     %r9                 /* mid >>= 1 (unsigned, values are non-negative) */

    cmp     %r10, (%rsi,%r9,8)  /* compare sorted[mid] with key (signed) */
    jl      .Lless              /* if sorted[mid] < key */

    mov     %r9, %rax           /* hi = mid */
    jmp     .Linner

.Lless:
    lea     1(%r9), %r11        /* lo = mid + 1 */
    jmp     .Linner

.Lstore:
    mov     %r11, (%r8)         /* store result (lo) */

    add     $8, %rcx            /* advance keys pointer */
    add     $8, %r8             /* advance idx pointer */
    dec     %rdx                /* decrement remaining key count */
    jmp     .Louter

.Lend:
    ret

.size lower_bound, .-lower_bound
