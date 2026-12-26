    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12    # n
    movq %rsi, %r13    # sorted
    movq %rdx, %r14    # q
    movq %rcx, %r15    # keys
    movq %r8,  %rbx    # idx

    testq %r14, %r14
    jz  .Ldone
    testq %r12, %r12
    jz  .Lall_n

.Lkey_loop:
    movq (%r15), %r11   # key
    movq $0, %r9        # lo
    movq %r12, %r10     # hi

.Lbin:
    cmpq %r10, %r9
    jge .Lfound
    leaq (%r9, %r10), %rax
    sarq %rax, 1        # mid = (lo + hi) / 2
    # sorted[mid]
    movq (%r13, %rax, 8), %r10
    cmpq %r11, %r10
    jge .Lhi_is_mid
    # sorted[mid] < key: lo = mid + 1
    addq $1, %rax
    movq %rax, %r9
    jmp .Lbin

.Lhi_is_mid:
    # sorted[mid] >= key: hi = mid
    movq %rax, %r10
    jmp .Lbin

.Lfound:
    movq %r9, (%rbx)
    addq $8, %r15
    addq $8, %rbx
    subq $1, %r14
    testq %r14, %r14
    jnz .Lkey_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Lall_n:
    # all keys get n as their index
    movq %r12, %r11
.Lall_n_loop:
    movq %r11, (%rbx)
    addq $8, %rbx
    subq $1, %r14
    testq %r14, %r14
    jnz .Lall_n_loop
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size lower_bound, .-lower_bound
