    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r15        # n
    movq %rsi, %r14        # sorted
    movq %rdx, %r13        # q
    movq %rcx, %r12        # keys
    movq %r8, %rbp         # idx

    xorl %ebx, %ebx        # t = 0
.Lloop_t:
    cmpq %r13, %rbx
    jae .Ldone

    movq (%r12,%rbx,8), %rax   # key = keys[t]

    xorl %ecx, %ecx        # low = 0
    movq %r15, %rdx        # high = n

.Lbsearch:
    cmpq %rdx, %rcx        # low < high ?
    jae .Lfound

    movq %rdx, %rsi
    subq %rcx, %rsi
    shrq $1, %rsi          # (high-low)/2
    addq %rcx, %rsi        # rsi = mid

    movq %rsi, %rdi
    shlq $3, %rdi
    movq (%r14,%rdi), %rdi # sorted[mid]
    cmpq %rax, %rdi
    jl  .Lless             # sorted[mid] < key

    movq %rsi, %rdx        # high = mid
    jmp .Lbsearch
.Lless:
    leaq 1(%rsi), %rcx     # low = mid+1
    jmp .Lbsearch

.Lfound:
    movq %rcx, (%rbp,%rbx,8)  # idx[t] = low
    incq %rbx
    jmp .Lloop_t

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size lower_bound, .-lower_bound
