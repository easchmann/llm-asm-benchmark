    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    // SysV args:
    //   rdi = n
    //   rsi = sorted
    //   rdx = q
    //   rcx = keys
    //   r8  = idx

    // Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Main loop: r15 = t index
    xorq    %r15, %r15

.Louter:
    // Load key for current query
    movq    (%rcx,%r15,8), %r10

    // Binary search: smallest i in [0,n] with sorted[i] >= key
    // r11 = lo residual, r12 = cnt
    xorq    %r11, %r11
    movq    %rdi, %r12

.Lbinloop:
    testq   %r12, %r12
    jle     .Lfound

    // half = cnt >> 1
    movq    %r12, %rbp
    sarq    $1, %rbp

    // mid = lo + half + 1
    movq    %r11, %rbx
    addq    %rbp, %rbx
    incq    %rbx

    // if sorted[mid] < key: lo = mid, cnt -= half+1
    // else: cnt = half
    movq    (%rsi,%rbx,8), %r13
    cmpq    %r10, %r13
    jl      .Lgo_right

    movq    %rbp, %r12
    jmp     .Lbinloop

.Lgo_right:
    movq    %rbx, %r11
    subq    %rbp, %r12
    decq    %r12
    jmp     .Lbinloop

.Lfound:
    // r11 = lo = result
    movq    %r11, (%r8,%r15,8)

    incq    %r15
    cmpq    %rdx, %r15
    jl      .Louter

    // Restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
