.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    pushq %r12
    pushq %r13

    # Arguments:
    #   %rdi = n (number of elements in sorted)
    #   %rsi = sorted (pointer to sorted array of long)
    #   %rdx = q (number of queries)
    #   %rcx = keys (pointer to array of query keys)
    #   %r8  = idx  (pointer to output array of indices)

    testq %rdx, %rdx
    jz .Ldone

.Louter_loop:
    movq (%rcx), %r9          # Load current key
    xorq %r10, %r10           # low = 0
    movq %rdi, %r11           # high = n

.Linner_loop:
    cmpq %r10, %r11
    jge .Linner_done          # Exit if low >= high

    leaq (%r10,%r11), %rax    # rax = low + high
    shrq %rax                 # mid = (low + high) / 2 (unsigned shift)
    leaq 1(%rax), %r12        # mid + 1
    movq (%rsi,%rax,8), %r13  # Load sorted[mid]

    cmpq %r9, %r13            # Compare key with sorted[mid]
    cmovl %r12, %r10          # if sorted[mid] < key: low = mid + 1
    cmovge %rax, %r11         # else: high = mid

    jmp .Linner_loop

.Linner_done:
    movq %r10, (%r8)          # Store result (lower bound index)
    addq $8, %rcx             # Advance keys pointer
    addq $8, %r8              # Advance idx pointer
    decq %rdx
    jnz .Louter_loop

.Ldone:
    popq %r13
    popq %r12
    ret

.size lower_bound, .-lower_bound
