    .text
    .globl lower_bound
    .type lower_bound,@function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq   %rbx
    pushq   %r12

    testq   %rdx, %rdx
    jle     .Ldone

    xorq    %r9, %r9          # t = 0

.Lqloop:
    movq    (%rcx,%r9,8), %r10   # key = keys[t]
    xorq    %r11, %r11           # lo = 0
    movq    %rdi, %rax            # hi = n

.Lbloop:
    cmpq    %r11, %rax
    jle     .Lbdone

    movq    %r11, %rbx
    addq    %rax, %rbx
    sarq    $1, %rbx               # mid = (lo + hi) / 2

    movq    (%rsi,%rbx,8), %r12    # sorted[mid]
    cmpq    %r10, %r12
    jl      .Lless

    movq    %rbx, %rax             # hi = mid
    jmp     .Lbloop

.Lless:
    leaq    1(%rbx), %r11          # lo = mid + 1
    jmp     .Lbloop

.Lbdone:
    movq    %r11, (%r8,%r9,8)      # idx[t] = lo

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lqloop

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound,.-lower_bound
