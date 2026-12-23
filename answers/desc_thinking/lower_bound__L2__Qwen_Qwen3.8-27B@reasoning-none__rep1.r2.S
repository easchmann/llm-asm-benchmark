    .file   "lower_bound.s"
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we will use: rbx, r12, r13, r14, r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register plan:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys (pointer)
    # r8  = idx (pointer)
    # rbx = loop counter for t (countdown from q)
    # r12 = current key value
    # r13 = ptr into keys
    # r14 = ptr into idx
    # r15 = ptr into sorted (base)
    # For binary search:
    #   rax = lo
    #   r11 = hi
    #   r9  = mid
    #   r10 = temp (address or value)

    movq    %rdx, %rbx        # rbx = q (loop counter)
    movq    %rcx, %r13        # r13 = keys ptr
    movq    %r8,  %r14        # r14 = idx ptr
    movq    %rsi, %r15        # r15 = sorted base

    # If q == 0, return immediately
    testq   %rbx, %rbx
    je      .Ldone

.Lloop:
    # Load current key
    movq    (%r13), %r12
    addq    $8, %r13

    # Binary search for lower_bound of r12 in sorted[0..n)
    # lo = 0, hi = n
    xorq    %rax, %rax        # lo = 0
    movq    %rdi, %r11        # hi = n

.Lbs_loop:
    # Check if lo == hi
    cmpq    %r11, %rax
    je      .Lbs_done

    # mid = lo + ((hi - lo) >> 1)
    # rax = lo, r11 = hi
    # Compute diff = hi - lo in r9
    movq    %r11, %r9         # r9 = hi
    subq    %rax, %r9         # r9 = hi - lo
    shrq    $1, %r9           # r9 = (hi - lo) / 2
    addq    %rax, %r9         # r9 = mid

    # Load sorted[mid] and compare with key (r12)
    # Address = r15 + mid * 8
    leaq    (%r15, %r9, 8), %r10
    movq    (%r10), %r10      # r10 = sorted[mid]

    cmpq    %r12, %r10
    jge     .Lbs_left         # sorted[mid] >= key: hi = mid
    # sorted[mid] < key: lo = mid + 1
    leaq    $1(%r9), %rax
    jmp     .Lbs_loop

.Lbs_left:
    # hi = mid
    movq    %r9, %r11
    jmp     .Lbs_loop

.Lbs_done:
    # rax = result (lo == hi)
    movq    %rax, (%r14)
    addq    $8, %r14

    # Next iteration
    subq    $1, %rbx
    jne     .Lloop

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size lower_bound, .-lower_bound
