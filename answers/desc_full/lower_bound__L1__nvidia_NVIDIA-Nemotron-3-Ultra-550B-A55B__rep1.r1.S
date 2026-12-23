/*
 * lower_bound implementation for x86-64 (System V ABI)
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * Registers on entry (System V AMD64 ABI):
 *   rdi = n
 *   rsi = sorted
 *   rdx = q
 *   rcx = keys
 *   r8  = idx
 *
 * We use:
 *   r9  = current key
 *   r10 = low
 *   r11 = high
 *   rax = mid
 *   r13 = sorted[mid] (callee-saved, saved/restored)
 *
 * Outer loop iterates over q queries.
 * Inner loop performs binary search with conditional branches.
 */

.section .text
.balign 16
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Save callee-saved register we will use */
    push    %r13

    /* rdx = q (loop counter) */
    test    %rdx, %rdx
    jz      .Lend

.Louter:
    /* Load current key */
    mov     (%rcx), %r9
    add     $8, %rcx            /* advance keys pointer */

    /* Binary search initialization */
    xor     %r10, %r10          /* low = 0 */
    mov     %rdi, %r11          /* high = n */

.Linner:
    cmp     %r10, %r11
    jge     .Lstore             /* exit when low >= high */

    /* mid = (low + high) >> 1 */
    mov     %r10, %rax
    add     %r11, %rax
    shr     %rax                /* logical shift right, indices are non-negative */

    /* Load sorted[mid] */
    mov     (%rsi,%rax,8), %r13

    /* Compare sorted[mid] with key (r9) */
    cmp     %r13, %r9           /* computes key - sorted[mid] */
    jl      .Lless              /* if sorted[mid] < key (signed) */

    /* sorted[mid] >= key -> high = mid */
    mov     %rax, %r11
    jmp     .Linner

.Lless:
    /* sorted[mid] < key -> low = mid + 1 */
    lea     1(%rax), %r10
    jmp     .Linner

.Lstore:
    /* Store result (low) */
    mov     %r10, (%r8)
    add     $8, %r8             /* advance idx pointer */

    /* Next query */
    dec     %rdx
    jnz     .Louter

.Lend:
    /* Restore callee-saved register */
    pop     %r13
    ret

.size lower_bound, .-lower_bound
