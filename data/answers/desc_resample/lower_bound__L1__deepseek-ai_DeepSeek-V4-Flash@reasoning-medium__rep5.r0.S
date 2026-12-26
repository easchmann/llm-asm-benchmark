.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    /* Save arguments in callee-saved registers */
    movq %rdi, %rbx    /* n */
    movq %rsi, %rbp    /* sorted */
    movq %rdx, %r12    /* q */
    movq %rcx, %r13    /* keys */
    movq %r8, %r14     /* idx */

    /* If q == 0, skip loop */
    testq %r12, %r12
    jz .Lend

.Lloop:
    /* Load current key */
    movq (%r13), %rcx

    /* Binary search: lo = 0, hi = n */
    xorl %edi, %edi
    movq %rbx, %rdx

    /* If lo == hi, skip search */
    cmpq %rdi, %rdx
    je .Lstore_bs

.Lbs_loop:
    /* mid = lo + (hi - lo) / 2 */
    movq %rdx, %r8
    subq %rdi, %r8
    shrq $1, %r8
    leaq (%rdi,%r8), %r9

    /* Compare sorted[mid] < key */
    cmpq %rcx, (%rbp,%r9,8)
    jl .Lgo_high       /* if sorted[mid] < key, move lo upward */
    movq %r9, %rdx     /* else hi = mid */
    jmp .Lbs_check
.Lgo_high:
    leaq 1(%r9), %rdi  /* lo = mid + 1 */
.Lbs_check:
    cmpq %rdi, %rdx
    jne .Lbs_loop

.Lstore_bs:
    /* Store result idx[t] = lo */
    movq %rdi, (%r14)

    /* Advance pointers */
    addq $8, %r13
    addq $8, %r14

    /* Decrement loop counter */
    decq %r12
    jnz .Lloop

.Lend:
    /* Restore callee-saved registers */
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
