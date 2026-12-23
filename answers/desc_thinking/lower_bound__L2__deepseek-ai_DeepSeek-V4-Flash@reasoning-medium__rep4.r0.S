/* lower_bound implementation in x86-64 AT&T assembly */
.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Preserve callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments into callee-saved registers */
    movq %rdi, %rbx          /* n */
    movq %rsi, %r12          /* sorted */
    movq %rdx, %r13          /* q */
    movq %rcx, %r14          /* keys */
    movq %r8, %r15           /* idx */

    xorl  %r10d, %r10d       /* t = 0 */

.Lloop:
    cmpq  %r13, %r10         /* t - q */
    jge   .Ldone             /* if t >= q, exit loop */

    movq  (%r14), %rdx       /* key = keys[t] */

    /* Binary search: lo = 0, hi = n */
    xorl  %esi, %esi         /* lo = 0 */
    movq  %rbx, %rdi         /* hi = n */

.Lbin:
    cmpq  %rdi, %rsi         /* lo - hi */
    jge   .Ldonebin          /* if lo >= hi, done */

    movq  %rdi, %rax         /* rax = hi */
    subq  %rsi, %rax         /* rax = hi - lo */
    shrq  $1, %rax           /* rax = (hi - lo) / 2 */
    addq  %rsi, %rax         /* rax = mid */

    movq  (%r12,%rax,8), %rcx /* rcx = sorted[mid] */

    cmpq  %rdx, %rcx         /* sorted[mid] - key */
    jl    .Lless             /* if sorted[mid] < key */

    movq  %rax, %rdi         /* hi = mid */
    jmp   .Lbin

.Lless:
    leaq  1(%rax), %rsi      /* lo = mid + 1 */
    jmp   .Lbin

.Ldonebin:
    movq  %rsi, (%r15)       /* idx[t] = lo */
    addq  $8, %r14           /* keys++ */
    addq  $8, %r15           /* idx++ */
    incq  %r10               /* t++ */
    jmp   .Lloop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
.size lower_bound, .-lower_bound
