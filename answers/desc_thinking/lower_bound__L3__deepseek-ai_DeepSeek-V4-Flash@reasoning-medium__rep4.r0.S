    .globl lower_bound
    .text
lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r9       # r9 = n
    testq %rdx, %rdx
    je .Ldone

.Lloop:
    movq (%rcx), %rbx     # key = *keys
    movq %r9, %r13        # high = n
    xorl %r12d, %r12d     # low = 0
.Lbs:
    cmpq %r13, %r12
    jae .Lfound
    movq %r13, %rax
    subq %r12, %rax
    shrq $1, %rax
    addq %r12, %rax       # mid = low + (high-low)/2
    movq (%rsi, %rax, 8), %r14  # r14 = sorted[mid]
    cmpq %rbx, %r14
    jge .Lhigh
    incq %rax
    movq %rax, %r12       # low = mid+1
    jmp .Lbs
.Lhigh:
    movq %rax, %r13       # high = mid
    jmp .Lbs
.Lfound:
    movq %r12, (%r8)      # *idx = low
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jne .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
