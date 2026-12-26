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
 *   r12 = mid+1 (callee-saved, saved/restored)
 *   r13 = sorted[mid] (callee-saved, saved/restored)
 *
 * Outer loop iterates over q queries.
 * Inner loop performs branchless binary search using conditional moves.
 */

.section .text
.balign 16
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Save callee-saved registers we will use */
    push    %r12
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
    shr     %rax

    /* mid+1 */
    lea     1(%rax), %r12

    /* Load sorted[mid] */
    mov     (%rsi,%rax,8), %r13

    /* Compare sorted[mid] with key (r9) */
    cmp     %r9, %r13           /* sets flags for r13 - r9 */

    /* if sorted[mid] < key -> low = mid+1 */
    cmovl   %r12, %r10

    /* else (sorted[mid] >= key) -> high = mid */
    cmovge  %rax, %r11

    jmp     .Linner

.Lstore:
    /* Store result */
    mov     %r10, (%r8)
    add     $8, %r8             /* advance idx pointer */

    /* Next query */
    dec     %rdx
    jnz     .Louter

.Lend:
    /* Restore callee-saved registers */
    pop     %r13
    pop     %r12
    ret

.size lower_bound, .-lower_bound
