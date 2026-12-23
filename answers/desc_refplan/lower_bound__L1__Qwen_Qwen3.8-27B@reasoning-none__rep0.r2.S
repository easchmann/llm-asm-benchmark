    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments (System V):
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    # Save n in r15, sorted base in r14
    movq %rdi, %r15
    movq %rsi, %r14

.Louter_loop:
    test %rdx, %rdx
    jle .Ldone

    # Load current key
    movq (%rcx), %r10       # r10 = keys[t]
    addq $8, %rcx

    # Binary search: find smallest i such that i == n or sorted[i] >= key
    xorq %r11, %r11         # lo = 0
    movq %r15, %rax         # hi = n

.Lbs_loop:
    cmpq %r11, %rax
    jge .Lbs_exit            # if lo >= hi, done

    # mid = (lo + hi) >> 1
    movq %r11, %r9
    addq %rax, %r9
    shrq $1, %r9

    # addr = sorted + 8 * mid
    leaq (%r14, %r9, 8), %r13
    movq (%r13), %r13        # r13 = sorted[mid]

    # Compare sorted[mid] with key (signed)
    cmpq %r13, %r10
    jge .Lhi_update           # if sorted[mid] >= key, hi = mid

    # lo = mid + 1
    addq $1, %r9
    movq %r9, %r11
    jmp .Lbs_loop

.Lhi_update:
    movq %r9, %rax            # hi = mid
    jmp .Lbs_loop

.Lbs_exit:
    movq %r11, (%r8)         # idx[t] = lo
    addq $8, %r8
    decq %rdx
    jmp .Louter_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
