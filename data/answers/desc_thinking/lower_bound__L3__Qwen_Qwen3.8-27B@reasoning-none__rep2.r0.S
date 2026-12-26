    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # System V calling convention:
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

    movq %rsi, %r12     # r12 = sorted
    movq %rdx, %r13     # r13 = q
    movq %rcx, %r14     # r14 = keys
    movq %r8, %r15      # r15 = idx
    movq %rdi, %r11     # r11 = n

    xorl %r10d, %r10d   # r10 = key index = 0
    testq %r13, %r13
    jz .Ldone

.Lkey_loop:
    movq (%r14, %r10, 8), %rax   # rax = key
    xorl %ebp, %ebp              # lo = 0
    movq %r11, %r9               # hi = n

    .Lbs_loop:
        cmpq %r9, %rbp
        jge .Lbs_done
        # mid = lo + (hi - lo) / 2
        movq %r9, %rcx
        subq %rbp, %rcx
        shrq %rcx, 1
        addq %rbp, %rcx          # rcx = mid
        movq (%r12, %rcx, 8), %rdx
        cmpq %rax, %rdx
        # if sorted[mid] < key: lo = mid + 1
        # else: hi = mid
        jge .Lbs_hi
        addq $1, %rcx
        movq %rcx, %rbp
        jmp .Lbs_loop
    .Lbs_hi:
        movq %rcx, %r9
        jmp .Lbs_loop

    .Lbs_done:
    movq %rbp, (%r15, %r10, 8)   # idx[i] = lo

    addq $1, %r10
    cmpq %r13, %r10
    jl .Lkey_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size lower_bound, .-lower_bound
