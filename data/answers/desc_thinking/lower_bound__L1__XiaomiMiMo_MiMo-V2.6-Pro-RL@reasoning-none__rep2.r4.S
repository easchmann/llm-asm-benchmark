    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    // Args: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r15

    xorq    %r15, %r15            // t = 0

.Louter:
    movq    (%rcx,%r15,8), %r10  // r10 = key
    xorq    %r11, %r11           // lo = 0
    movq    %rdi, %r12           // cnt = n

.Lbinloop:
    testq   %r12, %r12
    jle     .Lfound

    movq    %r12, %rbx           // half = cnt
    sarq    $1, %rbx             // half = cnt >> 1
    leaq    (%r11,%rbx), %r13    // mid = lo + half
    cmpq    %r10, (%rsi,%r13,8)  // sorted[mid] ? key
    jl      .Lgo_right

    // sorted[mid] >= key: search [lo, mid)
    movq    %rbx, %r12           // cnt = half
    jmp     .Lbinloop

.Lgo_right:
    // sorted[mid] < key: search [mid+1, lo+cnt)
    leaq    1(%r13), %r11        // lo = mid + 1
    subq    %rbx, %r12
    decq    %r12                 // cnt = cnt - half - 1
    jmp     .Lbinloop

.Lfound:
    movq    %r11, (%r8,%r15,8)   // idx[t] = lo
    incq    %r15                 // t++
    cmpq    %rdx, %r15
    jl      .Louter

    popq    %r15
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
