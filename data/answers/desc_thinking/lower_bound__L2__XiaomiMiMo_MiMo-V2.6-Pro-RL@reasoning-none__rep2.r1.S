    .text
    .globl lower_bound
    .type lower_bound, @function
    .p2align 4

lower_bound:
    /* Arguments:
       rdi: n
       rsi: sorted
       rdx: q
       rcx: keys
       r8:  idx
    */

    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    movq   %rdi, %r12         /* r12 = n */
    movq   %rsi, %r13         /* r13 = sorted */
    movq   %rdx, %r14         /* r14 = q */
    movq   %rcx, %r15         /* r15 = keys */
    movq   %r8,  %rbx         /* rbx = idx */

.Lloop_keys:
    movq   (%r15), %rax       /* rax = keys[t] */
    addq   $8, %r15           /* keys++ */

    /* binary search for lower bound */
    xorl   %ecx, %ecx         /* lo = 0 */
    movq   %r12, %rdx         /* hi = n */
    movq   %rax, %rsi         /* rsi = keys[t] */

.Lloop_search:
    cmpq   %rcx, %rdx
    jle    .Lfound

    movq   %rcx, %rax
    addq   %rdx, %rax
    shrq   $1, %rax           /* mid = lo + (hi-lo)/2 */

    movq   (%r13, %rax, 8), %r8   /* r8 = sorted[mid] */
    cmpq   %rsi, %r8
    jl     .Lgo_right

    movq   %rax, %rdx         /* hi = mid */
    jmp    .Lloop_search

.Lgo_right:
    incq   %rax
    movq   %rax, %rcx         /* lo = mid + 1 */
    jmp    .Lloop_search

.Lfound:
    movq   %rcx, (%rbx)       /* idx[t] = lo */
    addq   $8, %rbx           /* idx++ */
    decq   %r14               /* q-- */
    jnz    .Lloop_keys

    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size lower_bound, .-lower_bound
