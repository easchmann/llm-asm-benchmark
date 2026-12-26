.globl prefix_sum
.text

prefix_sum:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # Load arguments
    movq %rdi, %r12          # n → r12
    movq %rsi, %r13          # a  → r13
    # rdx already holds out pointer

    xorl %r8d, %r8d          # carry = 0
    xorl %eax, %eax          # i = 0

    # Compute number of 4-element groups
    movq %r12, %rcx
    shrq $2, %rcx            # rcx = n/4
    testq %rcx, %rcx
    jz .tail

.loop_4:
    # Load 4 longs from a[i..i+3]
    vmovups (%r13,%rax,8), %ymm0

    # Extract 4 elements
    vpextrq $0, %ymm0, %r9
    vpextrq $1, %ymm0, %r10
    vpextrq $2, %ymm0, %r11
    vpextrq $3, %ymm0, %rbx

    # Scalar prefix accumulation + store
    addq %r9, %r8
    movq %r8, (%rdx,%rax,8)
    addq %r10, %r8
    movq %r8, 8(%rdx,%rax,8)
    addq %r11, %r8
    movq %r8, 16(%rdx,%rax,8)
    addq %rbx, %r8
    movq %r8, 24(%rdx,%rax,8)

    addq $4, %rax
    decq %rcx
    jnz .loop_4

.tail:
    # Remaining elements: n % 4
    movq %r12, %rcx
    andq $3, %rcx            # remainder
    testq %rcx, %rcx
    jz .done

.tail_loop:
    movq (%r13,%rax,8), %r9
    addq %r9, %r8
    movq %r8, (%rdx,%rax,8)
    incq %rax
    decq %rcx
    jnz .tail_loop

.done:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret
