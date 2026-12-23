    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
    xorl    %r9d, %r9d              # i = 0
.Lkey_loop:
    movq    (%rcx,%r9,8), %rax      # key
    xorl    %r10d, %r10d            # base = 0
    movq    %rdi, %r11              # len = n
.Lsearch:
    testq   %r11, %r11
    jz      .Lfound
    movq    %r11, %rbx
    shrq    $1, %rbx                # half
    addq    %r10, %rbx              # mid = base + half
    cmpq    %rax, (%rsi,%rbx,8)     # sorted[mid] - key
    jl      .Lright
    subq    %r10, %rbx              # half
    movq    %rbx, %r11              # len = half
    jmp     .Lsearch
.Lright:
    addq    %r10, %r11              # len += base
    subq    %rbx, %r11              # len -= mid
    subq    $1, %r11                # len -= 1  (len - (half+1))
    leaq    1(%rbx), %r10           # base = mid + 1
    jmp     .Lsearch
.Lfound:
    movq    %r10, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lkey_loop
    popq    %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
