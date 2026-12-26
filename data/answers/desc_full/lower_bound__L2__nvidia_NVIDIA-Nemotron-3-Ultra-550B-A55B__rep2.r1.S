.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12

    /* Arguments (System V AMD64 ABI):
     * %rdi = n
     * %rsi = sorted
     * %rdx = q
     * %rcx = keys
     * %r8  = idx
     */
    movq %rdi, %r9          /* n -> %r9 */
    movq %rsi, %r10         /* sorted -> %r10 */
    /* %rdx = q (loop counter) */
    /* %rcx = keys (current key pointer) */
    /* %r8  = idx  (current output pointer) */

    testq %rdx, %rdx
    jz .L_done

.L_outer_loop:
    movq (%rcx), %rax       /* load current key */

    /* Binary search for lower bound of %rax in sorted[0..n-1] */
    xorq %rdi, %rdi         /* low = 0 */
    movq %r9, %rsi          /* high = n */

.L_bs_loop:
    cmpq %rdi, %rsi
    jge .L_bs_done

    /* mid = low + (high - low) / 2  (avoids overflow) */
    movq %rsi, %rbx
    subq %rdi, %rbx
    shrq %rbx
    addq %rdi, %rbx         /* %rbx = mid */

    leaq 1(%rbx), %r12      /* %r12 = mid + 1 */

    cmpq %rax, (%r10,%rbx,8)  /* compare sorted[mid] with key */
    /* if sorted[mid] < key: low = mid + 1 */
    /* else: high = mid */
    cmovl %r12, %rdi
    cmovge %rbx, %rsi
    jmp .L_bs_loop

.L_bs_done:
    movq %rdi, (%r8)        /* store result (low) */
    addq $8, %rcx           /* advance to next key */
    addq $8, %r8            /* advance to next output slot */
    decq %rdx
    jnz .L_outer_loop

.L_done:
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
