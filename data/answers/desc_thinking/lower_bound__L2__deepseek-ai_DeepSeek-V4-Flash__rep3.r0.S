/* lower_bound implementation in x86-64 AT&T syntax */

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /* System V calling convention:
         rdi = n
         rsi = sorted
         rdx = q
         rcx = keys
         r8  = idx
    */

    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    /* r12 = n, r13 = sorted, r14 = q */
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14

    /* zero rdx to use as offset */
    xorl %edx, %edx

.Lloop_keys:
    cmpq %r14, %rdx
    jge  .Ldone

    /* load current key */
    movq (%rcx,%rdx,8), %r10

    /* binary search range [0, n] */
    xorl %eax, %eax        /* lo = 0 */
    movq %r12, %r11        /* hi = n */

.Lbinary:
    cmpq %r11, %rax
    jge  .Lwrite

    /* mid = lo + (hi - lo) / 2 */
    movq %r11, %rbx
    subq %rax, %rbx        /* hi - lo */
    shrq $1, %rbx
    addq %rax, %rbx        /* mid */

    /* if sorted[mid] >= key  ->  hi = mid  */
    cmpq %r10, (%r13,%rbx,8)
    jge  .Lgo_left

    /* else lo = mid + 1 */
    incq %rax
    jmp  .Lbinary

.Lgo_left:
    movq %rbx, %r11
    jmp  .Lbinary

.Lwrite:
    /* store result to idx[rdx] */
    movq %rax, (%r8,%rdx,8)

    /* increment key index and loop */
    incq %rdx
    jmp  .Lloop_keys

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size lower_bound, .-lower_bound
