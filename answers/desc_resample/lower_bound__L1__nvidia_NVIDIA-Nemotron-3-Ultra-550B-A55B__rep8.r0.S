.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers we modify
    pushq %rbx
    pushq %r12

    # rbx = q (number of queries)
    movq %rdx, %rbx

    # rdi = n, rsi = sorted, rcx = keys, r8 = idx
.Louter_loop:
    # Load current key
    movq (%rcx), %rax
    addq $8, %rcx

    # Branchless binary search for lower bound
    xorq %r9, %r9            # low = 0
    movq %rdi, %r10          # high = n

.Linner_loop:
    # mid = (low + high) >> 1
    leaq (%r9,%r10), %r11
    shrq $1, %r11

    # val = sorted[mid]
    movq (%rsi,%r11,8), %rdx

    # mid_plus_1 = mid + 1
    leaq 1(%r11), %r12

    # Compare val with key
    cmpq %rax, %rdx
    # if val < key: low = mid + 1
    cmovl %r12, %r9
    # else: high = mid
    cmovge %r11, %r10

    # Continue while low < high
    cmpq %r9, %r10
    jg .Linner_loop

    # Store result
    movq %r9, (%r8)
    addq $8, %r8

    # Next query
    decq %rbx
    jnz .Louter_loop

    # Restore callee-saved registers and return
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
