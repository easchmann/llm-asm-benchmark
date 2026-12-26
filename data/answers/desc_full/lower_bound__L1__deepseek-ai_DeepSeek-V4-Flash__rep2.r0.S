    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # We'll use:
    #   r9  = current key pointer
    #   r10 = current output pointer
    #   r11 = loop counter (q)
    #   r12 = n
    #   r13 = sorted array base
    #   r14 = current key value
    #   r15 = temp for address calculations

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = sorted
    movq %rdx, %r11          # r11 = q
    movq %rcx, %r9           # r9 = keys
    movq %r8, %r10           # r10 = idx

    # Process queries
1:
    testq %r11, %r11
    jz 3f                    # if (q == 0) exit

    # Load key value
    movq (%r9), %r14         # r14 = keys[t]

    # Binary search on sorted[0..n-1]
    # Standard lower_bound: find first index with sorted[i] >= key
    movq $0, %rax            # low = 0
    movq %r12, %rbx          # high = n

2:
    cmpq %rbx, %rax
    jae 4f                   # while (low < high)

    # mid = low + (high - low) / 2
    movq %rbx, %rdx
    subq %rax, %rdx          # rdx = high - low
    shrq $1, %rdx            # rdx = (high - low) / 2
    addq %rax, %rdx          # rdx = mid

    # Compare sorted[mid] with key
    movq %rdx, %r15
    shlq $3, %r15            # offset = mid * 8
    addq %r13, %r15          # r15 = &sorted[mid]
    cmpq %r14, (%r15)        # sorted[mid] >= key?
    jb 5f                    # if less, go right
    # else go left
    movq %rdx, %rbx          # high = mid
    jmp 2b

5:  # sorted[mid] < key, go right
    leaq 1(%rdx), %rax       # low = mid + 1
    jmp 2b

4:  # Binary search done: rax = result index
    movq %rax, (%r10)        # idx[t] = result
    addq $8, %r9             # advance keys pointer
    addq $8, %r10            # advance idx pointer
    decq %r11
    jmp 1b

3:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
