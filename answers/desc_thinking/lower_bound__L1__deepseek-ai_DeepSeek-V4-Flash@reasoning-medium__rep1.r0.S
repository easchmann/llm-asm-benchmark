    .text
    .globl lower_bound
lower_bound:
    pushq %rbx
    testq %rdx, %rdx
    jz   .Ldone
    xorl %r9d, %r9d          /* t = 0 */
.Lloop:
    movq (%rcx,%r9,8), %r10  /* key = keys[t] */
    xorl %r11d, %r11d        /* lo = 0 */
    movq %rdi, %rax          /* hi = n */
.Lbin:
    cmpq %rax, %r11
    jae  .Lfound             /* if lo >= hi -> found */
    movq %r11, %rbx
    addq %rax, %rbx
    shrq $1, %rbx            /* mid = (lo+hi)/2 */
    cmpq %r10, (%rsi,%rbx,8) /* sorted[mid] < key? */
    jl   .Llo
    movq %rbx, %rax          /* hi = mid */
    jmp  .Lbin
.Llo:
    leaq 1(%rbx), %r11       /* lo = mid+1 */
    jmp  .Lbin
.Lfound:
    movq %r11, (%r8,%r9,8)   /* idx[t] = lo */
    incq %r9
    cmpq %rdx, %r9
    jl   .Lloop
.Ldone:
    popq %rbx
    ret
