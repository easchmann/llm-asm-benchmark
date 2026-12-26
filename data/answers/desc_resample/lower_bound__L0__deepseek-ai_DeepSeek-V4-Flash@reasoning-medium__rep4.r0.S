    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12   # n
    movq %rsi, %r13   # sorted
    movq %rdx, %r14   # q
    movq %rcx, %r15   # keys
    # r8 = idx (kept as is)

    xorq %r9, %r9     # t = 0
    jmp .L_test_t

.L_loop_t:
    # Load key = keys[t]
    movq (%r15, %r9, 8), %rax
    # Binary search for this key
    xorq %r10, %r10   # lo = 0
    movq %r12, %r11   # hi = n

.L_while:
    cmpq %r11, %r10   # lo < hi ?
    jge .L_store

    # mid = lo + (hi - lo) / 2
    movq %r11, %rbx
    subq %r10, %rbx
    shrq $1, %rbx
    addq %r10, %rbx

    # Compare sorted[mid] with key
    movq (%r13, %rbx, 8), %rcx
    cmpq %rax, %rcx   # sorted[mid] - key
    jge .L_else       # if sorted[mid] >= key: hi = mid

    # else: lo = mid + 1
    incq %rbx
    movq %rbx, %r10
    jmp .L_while

.L_else:
    movq %rbx, %r11   # hi = mid
    jmp .L_while

.L_store:
    movq %r10, (%r8, %r9, 8)  # idx[t] = lo
    incq %r9

.L_test_t:
    cmpq %r14, %r9
    jl .L_loop_t

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
