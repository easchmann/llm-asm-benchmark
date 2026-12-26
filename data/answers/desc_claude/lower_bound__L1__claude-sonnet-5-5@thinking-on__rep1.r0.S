    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
    pushq   %r12
    xorl    %r9d, %r9d              # t = 0
.Lquery:
    movq    (%rcx,%r9,8), %r10      # key
    xorl    %r11d, %r11d            # lo = 0
    movq    %rdi, %rax              # len = n
.Lloop:
    testq   %rax, %rax
    jz      .Lstore
    movq    %rax, %r12
    shrq    $1, %r12                # half
    leaq    (%r11,%r12), %rbx       # mid = lo + half
    cmpq    %r10, (%rsi,%rbx,8)     # sorted[mid] vs key
    jl      .Lright                 # sorted[mid] < key (signed)
    movq    %r12, %rax              # len = half
    jmp     .Lloop
.Lright:
    leaq    1(%rbx), %r11           # lo = mid + 1
    subq    %r12, %rax
    decq    %rax                    # len = len - half - 1
    jmp     .Lloop
.Lstore:
    movq    %r11, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lquery
    popq    %r12
    popq    %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
