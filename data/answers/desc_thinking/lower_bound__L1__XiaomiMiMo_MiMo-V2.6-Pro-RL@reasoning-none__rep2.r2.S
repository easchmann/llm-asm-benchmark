    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # SysV args:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Main loop: r15 = t index, r12 = cnt = n
    xorq    %r15, %r15

.Louter:
    # Load key for current query
    movq    (%rcx,%r15,8), %r10      # r10 = keys[t]

    # Binary search: smallest i in [0,n] with sorted[i] >= key
    xorq    %r11, %r11               # r11 = lo = 0
    movq    %rdi, %r12               # r12 = cnt = n

.Lbinloop:
    testq   %r12, %r12
    jle     .Lfound

    # half = cnt >> 1
    movq    %r12, %rbp
    sarq    $1, %rbp                 # rbp = half = cnt >> 1

    # mid = lo + half + 1
    movq    %r11, %rbx
    addq    %rbp, %rbx
    incq    %rbx                     # rbx = mid

    # if sorted[mid] < key: lo = mid, cnt -= half+1
    # else: cnt = half
    movq    (%rsi,%rbx,8), %r13      # r13 = sorted[mid]
    cmpq    %r10, %r13
    jl      .Lgo_right

    movq    %rbp, %r12               # cnt = half
    jmp     .Lbinloop

.Lgo_right:
    movq    %rbx, %r11               # lo = mid
    subq    %rbp, %r12               # cnt -= half
    decq    %r12                     # cnt -= 1
    jmp     .Lbinloop

.Lfound:
    # r11 = lo = result
    movq    %r11, (%r8,%r15,8)

    incq    %r15
    cmpq    %rdx, %r15
    jl      .Louter

    # Restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
