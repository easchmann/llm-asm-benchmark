    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
    xorl    %r9d, %r9d              # t = 0
.Lkey_loop:
    movq    (%rcx,%r9,8), %r10      # key
    xorl    %eax, %eax              # base = 0
    movq    %rdi, %r11              # len = n
.Lsearch:
    testq   %r11, %r11
    jle     .Lstore
    movq    %r11, %rbx
    shrq    $1, %rbx                # rbx = half
    addq    %rax, %rbx              # rbx = mid = base + half
    cmpq    %r10, (%rsi,%rbx,8)     # sorted[mid] vs key
    jl      .Lright
    shrq    $1, %r11                # len = half
    jmp     .Lsearch
.Lright:
    subq    %rbx, %r11              # len -= mid
    addq    %rax, %r11              # len = len - mid + base = len - half
    decq    %r11                    # len = len - half - 1
    leaq    1(%rbx), %rax           # base = mid + 1
    jmp     .Lsearch
.Lstore:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lkey_loop
    popq    %rbx
    ret
.Ldone:
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
