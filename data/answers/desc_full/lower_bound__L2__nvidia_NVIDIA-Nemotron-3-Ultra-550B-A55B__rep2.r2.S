.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Save callee-saved register %rbx */
    pushq %rbx

    /* Arguments (System V AMD64 ABI):
     * %rdi = n
     * %rsi = sorted
     * %rdx = q
     * %rcx = keys
     * %r8  = idx
     */
    movq %rdi, %r9          /* %r9 = n (preserved across outer loop) */
    movq %rsi, %r10         /* %r10 = sorted (preserved across outer loop) */
    /* %rdx = q (loop counter) */
    /* %rcx = keys (current key pointer) */
    /* %r8  = idx  (current output pointer) */

    testq %rdx, %rdx
    jz .L_done              /* q >= 1 per problem statement, but safe guard */

.L_outer_loop:
    movq (%rcx), %rax       /* Load current key into %rax */

    /* Binary search for lower bound of %rax in sorted[0..n-1] */
    /* Invariant: answer is in [low, high] */
    xorq %rdi, %rdi         /* %rdi = low = 0 */
    movq %r9, %rsi          /* %rsi = high = n */

.L_bs_loop:
    cmpq %rdi, %rsi         /* Compare low and high */
    jge .L_bs_done          /* If low >= high, done (answer is low) */

    /* mid = low + (high - low) / 2 */
    movq %rsi, %rbx         /* %rbx = high */
    subq %rdi, %rbx         /* %rbx = high - low */
    shrq %rbx               /* %rbx = (high - low) / 2 */
    addq %rdi, %rbx         /* %rbx = mid */

    /* Compare key (%rax) with sorted[mid] */
    /* cmpq computes sorted[mid] - key */
    cmpq %rax, (%r10,%rbx,8)

    /* If sorted[mid] < key (signed less), then low = mid + 1 */
    /* Else high = mid */
    jl .L_key_greater       /* Jump if sorted[mid] < key (SF != OF) */

    /* sorted[mid] >= key */
    movq %rbx, %rsi         /* high = mid */
    jmp .L_bs_loop

.L_key_greater:
    /* sorted[mid] < key */
    leaq 1(%rbx), %rdi      /* low = mid + 1 */
    jmp .L_bs_loop

.L_bs_done:
    /* Result is in %rdi (low) */
    movq %rdi, (%r8)        /* Store result to idx */

    /* Advance pointers and decrement counter */
    addq $8, %rcx           /* Next key */
    addq $8, %r8            /* Next output slot */
    decq %rdx               /* Decrement q */
    jnz .L_outer_loop       /* Loop if q > 0 */

.L_done:
    popq %rbx
    ret

.size lower_bound, .-lower_bound
