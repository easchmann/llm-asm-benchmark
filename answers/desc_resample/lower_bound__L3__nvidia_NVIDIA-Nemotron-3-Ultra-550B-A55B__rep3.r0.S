.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* sorted */
    movq    %rdx, %rbx          /* q */
    movq    %rcx, %r14          /* keys */
    movq    %r8,  %r15          /* idx */

    /* Loop over all keys */
    testq   %rbx, %rbx
    jz      .Ldone

.Lloop_keys:
    movq    (%r14), %rax        /* load key */

    /* Binary search: low in %rdi, high in %rsi */
    xorq    %rdi, %rdi          /* low = 0 */
    movq    %r12, %rsi          /* high = n */

.Lbinsearch:
    cmpq    %rdi, %rsi
    jge     .Lbinsearch_done    /* if low >= high, exit */

    /* mid = (low + high) >> 1 */
    movq    %rdi, %rcx
    addq    %rsi, %rcx
    shrq    $1, %rcx

    /* Load sorted[mid] */
    movq    (%r13,%rcx,8), %rdx

    /* Compare sorted[mid] with key */
    cmpq    %rax, %rdx          /* sets flags for rdx - rax */

    /* Prepare mid+1 */
    leaq    1(%rcx), %rdx

    /* if sorted[mid] < key (signed) then low = mid+1 */
    cmovl   %rdx, %rdi
    /* else high = mid */
    cmovge  %rcx, %rsi

    jmp     .Lbinsearch

.Lbinsearch_done:
    /* Store result (low) into idx */
    movq    %rdi, (%r15)

    /* Advance to next key and idx */
    addq    $8, %r14
    addq    $8, %r15
    decq    %rbx
    jnz     .Lloop_keys

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
