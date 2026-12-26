    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %r12
    movq    %r8, %r12               # r12 = idx
    xorl    %r8d, %r8d              # r8 = t
.Lquery:
    movq    (%rcx,%r8,8), %r10      # r10 = key
    xorl    %r11d, %r11d            # r11 = lo
    movq    %rdi, %rax              # rax = hi
.Lloop:
    cmpq    %rax, %r11
    jge     .Lend                   # lo >= hi
    leaq    (%r11,%rax), %r9
    shrq    $1, %r9                 # mid = (lo+hi)/2
    cmpq    %r10, (%rsi,%r9,8)      # sorted[mid] vs key
    jl      .Lright                 # sorted[mid] < key
    movq    %r9, %rax               # hi = mid
    jmp     .Lloop
.Lright:
    leaq    1(%r9), %r11            # lo = mid + 1
    jmp     .Lloop
.Lend:
    movq    %r11, (%r12,%r8,8)
    incq    %r8
    cmpq    %rdx, %r8
    jl      .Lquery
    popq    %r12
.Ldone:
    ret
