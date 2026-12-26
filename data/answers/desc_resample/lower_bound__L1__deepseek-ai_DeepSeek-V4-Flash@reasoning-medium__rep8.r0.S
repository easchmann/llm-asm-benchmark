.text
.globl lower_bound
lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move args to callee-saved registers for the duration of the function
    movq %rdi, %r12    # n
    movq %rsi, %r13    # sorted
    movq %rdx, %r14    # q
    movq %rcx, %r15    # keys
    movq %r8, %rbx     # idx

    xorq %r8, %r8      # t = 0

.Lloop_query:
    cmpq %r14, %r8     # while (t < q)
    jge .Ldone

    movq (%r15,%r8,8), %rax   # key = keys[t]

    xorq %r9, %r9      # lo = 0
    movq %r12, %r10    # hi = n

.Lbinary_loop:
    cmpq %r9, %r10     # while (lo < hi)
    jle .Lend_binary

    # mid = lo + (hi - lo) / 2
    movq %r10, %rdx
    subq %r9, %rdx     # hi - lo
    shrq $1, %rdx      # (hi - lo) / 2
    addq %r9, %rdx     # mid
    movq %rdx, %r11    # save mid

    movq (%r13,%r11,8), %rcx  # sorted[mid]
    cmpq %rax, %rcx    # sorted[mid] < key ?
    jl .Lset_lo        # if yes, go to lo = mid + 1

    # else hi = mid
    movq %r11, %r10
    jmp .Lbinary_loop

.Lset_lo:
    leaq 1(%r11), %r9  # lo = mid + 1
    jmp .Lbinary_loop

.Lend_binary:
    # idx[t] = lo
    movq %r9, (%rbx,%r8,8)

    incq %r8           # t++
    jmp .Lloop_query

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
