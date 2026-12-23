    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Args:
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

    # r14 = rdi (n) -- keep n for inner loop high bound
    movq %rdi, %r14
    # r12 = 0 (t, outer loop counter)
    xorq %r12, %r12
    # r13 = q
    movq %rdx, %r13

    outer_loop:
    # t < q ?
    cmpq %r12, %r13
    jge .done

    # r9 = keys[t]
    movq (%rcx,%r12,8), %r9

    # Binary search for lower_bound of r9 in sorted[0..n-1]
    # low = 0, high = n
    xorq %r15, %r15        # low = 0
    movq %r14, %r10        # high = n

    inner_loop:
    cmpq %r15, %r10
    jge .inner_done        # low >= high -> done

    # mid = (low + high) >> 1
    movq %r15, %rax
    addq %r10, %rax
    sarq $1, %rax          # rax = mid

    # sorted[mid]
    movq (%rsi,%rax,8), %r11

    # if sorted[mid] >= key -> high = mid
    # else low = mid + 1
    cmpq %r9, %r11
    jae .ge_case
    # sorted[mid] < key: low = mid + 1
    leaq 1(%rax), %r15
    jmp .inner_loop
.ge_case:
    # sorted[mid] >= key: high = mid
    movq %rax, %r10
    jmp .inner_loop

.inner_done:
    # answer is in r15 (low)
    movq %r15, (%r8,%r12,8)

    incq %r12
    jmp .outer_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size lower_bound, .-lower_bound
