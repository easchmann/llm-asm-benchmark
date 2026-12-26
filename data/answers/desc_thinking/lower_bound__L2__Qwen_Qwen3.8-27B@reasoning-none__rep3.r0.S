    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # System V AMD64 ABI:
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8 = idx

    # Save callee-saved registers we will use
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # We need to allocate stack space for local variables.
    # We'll keep it simple: use a local array for temp results if needed,
    # but actually we can just write directly to idx.
    
    # Let's use:
    # %rbx = n
    # %r12 = sorted
    # %r13 = q
    # %r14 = keys
    # %r15 = idx

    movq %rdi, %rbx       # n
    movq %rsi, %r12       # sorted
    movq %rdx, %r13       # q
    movq %rcx, %r14       # keys
    movq %r8,  %r15       # idx

    # If q == 0, return immediately
    cmpq $0, %r13
    jne 1f
    jmp 2f

1:
    # Loop over each key
    movq $0, %rax         # t = 0

.t_loop:
    # Check if t >= q
    cmpq %r13, %rax
    jge .t_done

    # Load keys[t]
    movq (%r14,%rax,8), %rcx  # q_val = keys[t]

    # Binary search for lower_bound in sorted[0..n)
    # We want the smallest i in [0, n] such that sorted[i] >= q_val
    # If no such i exists (i.e., all elements < q_val), return n.

    # Standard lower_bound:
    # lo = 0, hi = n
    # while (lo < hi) {
    #     mid = (lo + hi) / 2
    #     if (sorted[mid] < q_val)
    #         lo = mid + 1
    #     else
    #         hi = mid
    # }
    # return lo

    xorq %r11, %r11      # lo = 0
    movq %rbx, %r10      # hi = n

.bs_loop:
    cmpq %r10, %r11
    jge .bs_done         # if lo >= hi, done

    # mid = (lo + hi) / 2
    leaq (%r11,%r10), %r9
    shrq $1, %r9         # mid = (lo + hi) / 2

    # Load sorted[mid]
    movq (%r12,%r9,8), %r8  # sorted[mid]

    # Compare: if sorted[mid] < q_val, then lo = mid + 1
    cmpl %rcx, %r8
    jl .bs_left

    # sorted[mid] >= q_val, so hi = mid
    movq %r9, %r10
    jmp .bs_loop

.bs_left:
    # sorted[mid] < q_val, so lo = mid + 1
    leaq 1(%r9), %r11
    jmp .bs_loop

.bs_done:
    # %r11 = lo = answer
    movq %r11, (%r15,%rax,8)  # idx[t] = lo

    incq %rax
    jmp .t_loop

.t_done:
2:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size lower_bound, .-lower_bound
