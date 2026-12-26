/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) */
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Save callee-saved registers that we will use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move parameters to callee-saved registers for the duration */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* sorted */
    movq %rdx, %r14          /* q */
    movq %rcx, %r15          /* keys */
    movq %r8, %rbx           /* idx */

    xorl %ecx, %ecx          /* i = 0 */

.Lloop_keys:
    cmpq %r14, %rcx          /* if i >= q, done */
    jge .Ldone

    movq (%r15,%rcx,8), %r9  /* key = keys[i] */

    /* Binary search for lower_bound in sorted[0..n) */
    xorl %r10d, %r10d        /* low = 0 */
    movq %r12, %r11          /* high = n */

.Lbin_search:
    cmpq %r10, %r11          /* if high <= low, exit */
    jle .Lbin_done

    movq %r10, %rax
    addq %r11, %rax
    shrq %rax                /* mid = (low + high) / 2 */

    cmpq %r9, (%r13,%rax,8)  /* sorted[mid] - key */
    jge .Lset_high

    /* sorted[mid] < key */
    leaq 1(%rax), %r10       /* low = mid + 1 */
    jmp .Lbin_search

.Lset_high:
    movq %rax, %r11          /* high = mid */
    jmp .Lbin_search

.Lbin_done:
    movq %r10, (%rbx,%rcx,8) /* idx[i] = low */

    incq %rcx                /* i++ */
    jmp .Lloop_keys

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
