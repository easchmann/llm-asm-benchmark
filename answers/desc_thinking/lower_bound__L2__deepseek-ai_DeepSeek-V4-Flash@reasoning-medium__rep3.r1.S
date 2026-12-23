    .text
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
    movq    %rdx, %r14          /* q */
    movq    %rcx, %r15          /* keys */
    movq    %r8, %rbx           /* idx */

    xorl    %ecx, %ecx          /* t = 0 */
.Louter:
    cmpq    %r14, %rcx          /* t < q? */
    jge     .Ldone

    movq    (%r15,%rcx,8), %rax /* key = keys[t] */

    /* binary search: lo = rsi, hi = rdx, key = rax */
    xorl    %esi, %esi          /* lo = 0 */
    movq    %r12, %rdx          /* hi = n */

.Lbin:
    cmpq    %rdx, %rsi          /* lo < hi? */
    jge     .Lbin_done

    /* mid = lo + (hi - lo) / 2 */
    movq    %rdx, %rdi
    subq    %rsi, %rdi
    shrq    $1, %rdi
    addq    %rsi, %rdi

    /* compare sorted[mid] with key */
    cmpq    %rax, (%r13,%rdi,8)
    jge     .Lge                /* if sorted[mid] >= key -> hi = mid */
    leaq    1(%rdi), %rsi       /* else lo = mid + 1 */
    jmp     .Lbin
.Lge:
    movq    %rdi, %rdx
    jmp     .Lbin

.Lbin_done:
    movq    %rsi, (%rbx,%rcx,8) /* idx[t] = lo */
    incq    %rcx
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
