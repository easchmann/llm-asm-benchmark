	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to our working registers
    movq    %rdi, %r15        # r15 = n
    # rsi = sorted (stays in rsi)
    movq    %rdx, %r12        # r12 = q
    movq    %rcx, %r13        # r13 = keys
    movq    %r8,  %r14        # r14 = idx

    xorq    %rcx, %rcx        # t = 0

    .Louter_loop:
    cmpq    %r12, %rcx        # if t >= q, exit
    jge     .Ldone

    # Load key value
    movq    (%r13, %rcx, 8), %r10   # r10 = keys[t]

    # Initialize binary search: lo=0, hi=n
    xorq    %rdi, %rdi        # lo = 0
    movq    %r15, %rdx        # hi = n

    .Linner_loop:
    cmpq    %rdx, %rdi        # if lo >= hi, exit
    jge     .Linner_done

    # mid = lo + (hi - lo) / 2
    # We need to be careful with register usage here.
    # rax = hi - lo
    movq    %rdx, %rax
    subq    %rdi, %rax
    shrq    $1, %rax          # rax = (hi - lo) / 2
    addq    %rdi, %rax        # rax = mid

    # We need to preserve mid for potential use in 'lo = mid + 1'
    # Let's move mid to rbx to free rax for loading sorted[mid]
    movq    %rax, %rbx        # rbx = mid

    # Load sorted[mid]
    # Address = rsi + rax * 8 (since rax is still mid)
    movq    (%rsi, %rax, 8), %rax   # rax = sorted[mid]

    # Compare: if sorted[mid] < key, then lo = mid + 1, else hi = mid
    # cmp %r10, %rax sets flags based on rax - r10
    # If rax < r10, then CF=1 (for unsigned) or SF != OF (for signed)
    # We want signed comparison: if sorted[mid] < key
    cmpq    %r10, %rax
    jl      .Lgo_left         # if sorted[mid] < key (signed)

    # hi = mid
    # rbx holds mid
    movq    %rbx, %rdx
    jmp     .Linner_loop

    .Lgo_left:
    # lo = mid + 1
    # rbx holds mid
    addq    $1, %rbx          # rbx = mid + 1
    movq    %rbx, %rdi        # lo = mid + 1
    jmp     .Linner_loop

    .Linner_done:
    # Store result: idx[t] = lo (rdi)
    movq    %rdi, (%r14, %rcx, 8)

    incq    %rcx              # t++
    jmp     .Louter_loop

    .Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
