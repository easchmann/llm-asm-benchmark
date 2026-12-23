    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # align stack

    movq %rdi, %rbp            # rbp = n
    movq %rsi, %rbx            # rbx = sorted base
    movq %rdx, %r14            # r14 = q
    movq %rcx, %r15            # r15 = keys base
    movq %r8, %r13             # r13 = idx base

    xorl %r12d, %r12d          # t = 0 (index into keys)

.Lloop_queries:
    cmpq %r14, %r12
    jge .Ldone

    movq (%r15,%r12,8), %rdi   # x = keys[t]
    movq %rbp, %rsi            # high = n
    xorl %edx, %edx            # low = 0

.Lbinary:
    cmpq %rsi, %rdx
    jge .Lfound

    leaq (%rdx,%rsi), %rax
    shrq $1, %rax              # mid = (low+high)>>1

    movq (%rbx,%rax,8), %rcx   # sorted[mid]
    cmpq %rcx, %rdi
    jg .Lgreater
    movq %rax, %rsi            # high = mid
    jmp .Lbinary

.Lgreater:
    leaq 1(%rax), %rdx         # low = mid+1
    jmp .Lbinary

.Lfound:
    movq %rdx, (%r13,%r12,8)   # idx[t] = low
    incq %r12
    jmp .Lloop_queries

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
