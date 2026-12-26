.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Prologue: save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers */
    movq %rdi, %r12        /* n */
    movq %rdx, %r13        /* q */
    movq %rcx, %r14        /* keys */
    /* %rsi = sorted (already in place) */
    /* %r8  = idx (already in place) */

    xorq %rbx, %rbx        /* t = 0 */

outer_loop:
    cmpq %r13, %rbx        /* compare t with q */
    jge epilogue           /* if t >= q, exit */

    /* Load key = keys[t] */
    movq (%r14,%rbx,8), %r15

    /* Binary search initialization */
    xorq %r9, %r9          /* lo = 0 */
    movq %r12, %r10        /* hi = n */

inner_loop:
    cmpq %r10, %r9         /* compare lo with hi */
    jge store_result       /* if lo >= hi, exit inner loop */

    /* mid = lo + (hi - lo) / 2 */
    movq %r10, %r11        /* r11 = hi */
    subq %r9, %r11         /* r11 = hi - lo */
    shrq $1, %r11          /* r11 = (hi - lo) / 2 */
    addq %r9, %r11         /* r11 = mid = lo + (hi - lo) / 2 */

    /* Load sorted[mid] */
    movq (%rsi,%r11,8), %rax

    /* Compare sorted[mid] with key */
    cmpq %r15, %rax
    jl less_than           /* if sorted[mid] < key, lo = mid + 1 */
    /* else branch: hi = mid */
    movq %r11, %r10
    jmp inner_loop

less_than:
    /* lo = mid + 1 */
    leaq 1(%r11), %r9
    jmp inner_loop

store_result:
    /* idx[t] = lo */
    movq %r9, (%r8,%rbx,8)

    /* Increment t and continue */
    incq %rbx
    jmp outer_loop

epilogue:
    /* Restore callee-saved registers in reverse order */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.size lower_bound, .-lower_bound
