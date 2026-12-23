.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    testq %rdx, %rdx
    jle .Lreturn

    # Use r9 for outer loop counter t
    # Use r10 for q
    movq %rdx, %r10
    xorq %r9, %r9

.outer_loop:
    cmpq %r10, %r9
    jge .Lreturn

    # Load keys[t] into r11
    movq (%rcx,%r9,8), %r11

    # Binary search
    xorq %rax, %rax       # lo = 0
    movq %rdi, %rbx       # hi = n

.binary_loop:
    cmpq %rbx, %rax
    jge .Lstore_idx

    # mid = lo + (hi - lo) / 2
    movq %rbx, %r12
    subq %rax, %r12
    shrq $1, %r12
    addq %rax, %r12       # r12 = mid

    # Load sorted[mid]
    movq (%rsi,%r12,8), %r13

    # Compare sorted[mid] < keys[t]
    cmpq %r11, %r13
    jl .Lless
    # else hi = mid
    movq %r12, %rbx
    jmp .binary_loop

.Lless:
    # lo = mid + 1
    leaq 1(%r12), %rax
    jmp .binary_loop

.Lstore_idx:
    # Store lo (in rax) to idx[t]
    movq %rax, (%r8,%r9,8)

    incq %r9
    jmp .outer_loop

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size lower_bound, .-lower_bound
