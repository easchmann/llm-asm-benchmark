    .text
    .globl lower_bound
    .type lower_bound,@function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jle     .Ldone

    xorq    %r9, %r9          # r9 = i (index into keys/idx)

.Lkeyloop:
    cmpq    %rdx, %r9
    jge     .Ldone

    movq    (%rcx,%r9,8), %rax   # rax = key = keys[i]
    xorq    %r10, %r10           # r10 = lo = 0
    movq    %rdi, %r11           # r11 = hi = n

.Lbsloop:
    cmpq    %r11, %r10
    jge     .Lstore

    movq    %r10, %r12
    addq    %r11, %r12
    sarq    $1, %r12              # r12 = mid = (lo+hi)/2

    movq    (%rsi,%r12,8), %r13   # r13 = sorted[mid]
    cmpq    %rax, %r13
    jl      .Llower

    movq    %r12, %r11            # hi = mid
    jmp     .Lbsloop

.Llower:
    leaq    1(%r12), %r10         # lo = mid+1
    jmp     .Lbsloop

.Lstore:
    movq    %r10, (%r8,%r9,8)     # idx[i] = lo
    incq    %r9
    jmp     .Lkeyloop

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound
