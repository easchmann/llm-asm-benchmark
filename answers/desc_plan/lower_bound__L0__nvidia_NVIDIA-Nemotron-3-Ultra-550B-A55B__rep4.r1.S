.section .text
.global lower_bound
.type lower_bound, @function
lower_bound:
    /* Prologue: save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers */
    movq %rdi, %r12          /* r12 = n */
    movq %rsi, %r13          /* r13 = sorted */
    movq %rdx, %r14          /* r14 = q */
    movq %rcx, %r15          /* r15 = keys */
    movq %r8,  %rbx          /* rbx = idx */

.Louter:
    /* Check if all queries processed */
    testq %r14, %r14
    jz    .Ldone

    /* Load current key */
    movq (%r15), %r8         /* r8 = keys[t] */

    /* Binary search initialization: lo = 0, hi = n */
    xorq %rcx, %rcx          /* rcx = lo = 0 */
    movq %r12, %rdx          /* rdx = hi = n */

.Linner:
    /* while (lo < hi) */
    cmpq %rdx, %rcx
    jge   .Linner_done

    /* mid = lo + (hi - lo) / 2 */
    movq %rdx, %rax
    subq %rcx, %rax
    shrq $1, %rax
    addq %rcx, %rax          /* rax = mid */

    /* Load sorted[mid] */
    movq (%r13,%rax,8), %r9  /* r9 = sorted[mid] */

    /* Compare with key */
    cmpq %r8, %r9            /* sets flags for (sorted[mid] - key) */

    /* Prepare mid + 1 in r9 */
    leaq 1(%rax), %r9        /* r9 = mid + 1 */

    /* Branchless update:
     * if (sorted[mid] < key) lo = mid + 1 else hi = mid */
    cmovl  %r9, %rcx         /* cmovl  -> if less (SF != OF) */
    cmovge %rax, %rdx        /* cmovge -> if greater or equal (SF == OF) */

    jmp    .Linner

.Linner_done:
    /* Store result idx[t] = lo */
    movq %rcx, (%rbx)

    /* Advance to next query */
    addq $8, %r15            /* keys++ */
    addq $8, %rbx            /* idx++ */
    decq %r14                /* q-- */
    jnz    .Louter

.Ldone:
    /* Epilogue: restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
