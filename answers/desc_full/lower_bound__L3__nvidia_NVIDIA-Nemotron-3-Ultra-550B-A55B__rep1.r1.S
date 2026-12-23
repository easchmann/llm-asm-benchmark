.section .text
.global lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    # Move arguments to callee-saved registers
    movq %rdi, %rbx     # n
    movq %rsi, %rbp     # sorted
    movq %rcx, %r12     # keys
    movq %r8, %r13      # idx
    movq %rdx, %r14     # q

    # Main loop over keys
    .align 16
.L_key_loop:
    # Load key
    movq (%r12), %rax
    addq $8, %r12

    # Binary search for this key
    xorq %rdi, %rdi        # low = 0
    movq %rbx, %rsi        # high = n

    .align 16
.L_binsearch:
    # Exit when low >= high
    cmpq %rsi, %rdi
    jge .L_binsearch_done

    # mid = (low + high) / 2
    movq %rdi, %rcx
    addq %rsi, %rcx
    shrq $1, %rcx          # mid

    # Load sorted[mid]
    movq (%rbp, %rcx, 8), %rdx

    # Compare sorted[mid] with key
    cmpq %rax, %rdx
    # If sorted[mid] < key: low = mid + 1
    # Else: high = mid
    leaq 1(%rcx), %rdx     # mid+1
    cmovl %rdx, %rdi       # if less, low = mid+1
    cmovge %rcx, %rsi      # if greater or equal, high = mid

    jmp .L_binsearch

.L_binsearch_done:
    # Result in rdi (low)
    movq %rdi, (%r13)
    addq $8, %r13

    # Next key
    decq %r14
    jnz .L_key_loop

    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
