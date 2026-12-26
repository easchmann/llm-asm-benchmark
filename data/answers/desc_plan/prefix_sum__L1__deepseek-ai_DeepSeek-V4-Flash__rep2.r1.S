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

    # Extract the four 64-bit values without vpextrq
    # We use vmovq to get low 64 bits, then vpermq to rotate
    # and repeat until all four are in GPRs.
    # Method: for k=0..3, copy ymm0 to ymm1, rotate ymm1 by k, vmovq
    # But simpler: use vmovq for lane 0, then vpermq to shift and vmovq again.
    
    vmovq %xmm0, %r9        # r9 = a[i+0] (low 64 bits)
    vpermq $0x39, %ymm0, %ymm1   # rotate right by 1 qword
    vmovq %xmm1, %r10       # r10 = a[i+1]
    vpermq $0x39, %ymm1, %ymm1   # rotate again
    vmovq %xmm1, %r11       # r11 = a[i+2]
    vpermq $0x39, %ymm1, %ymm1   # rotate again
    vmovq %xmm1, %rbx       # rbx = a[i+3]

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
