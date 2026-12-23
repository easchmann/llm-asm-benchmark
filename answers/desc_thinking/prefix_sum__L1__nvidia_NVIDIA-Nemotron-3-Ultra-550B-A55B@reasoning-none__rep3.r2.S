.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # %rdi = n (count)
    # %rsi = a (input pointer)
    # %rdx = out (output pointer)
    movq %rdi, %r10         # n
    movq %rsi, %r11         # a
    movq %rdx, %r12         # out

    testq %r10, %r10
    jle .Lexit              # n <= 0 (should not happen per spec n>=1)

    # Scalar loop for n < 4 or as main loop for simplicity and correctness
    xorq %rax, %rax                 # running sum = 0
    movq %r10, %rcx                 # count
    testq %rcx, %rcx
    jle .Lexit

.Lscalar_loop:
    movq (%r11), %rbx
    addq %rbx, %rax
    movq %rax, (%r12)
    addq $8, %r11
    addq $8, %r12
    decq %rcx
    jne .Lscalar_loop

.Lexit:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size prefix_sum, .-prefix_sum
