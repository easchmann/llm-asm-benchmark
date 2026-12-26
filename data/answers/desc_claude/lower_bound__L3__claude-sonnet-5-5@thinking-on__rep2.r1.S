    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret
    pushq   %rbx
    pushq   %r12
    xorl    %eax, %eax              # i = 0
.Lkey:
    movq    (%rcx,%rax,8), %r11     # key
    xorl    %r9d, %r9d              # lo = 0
    movq    %rdi, %r10              # len = n
.Lsearch:
    testq   %r10, %r10
    jz      .Ldone
    movq    %r10, %rbx
    shrq    $1, %rbx                # half
    leaq    (%r9,%rbx), %r12        # mid
    cmpq    %r11, (%rsi,%r12,8)     # sorted[mid] - key
    jl      .Lless
    movq    %rbx, %r10              # len = half
    jmp     .Lsearch
.Lless:
    leaq    1(%r12), %r9            # lo = mid + 1
    subq    %rbx, %r10
    decq    %r10                    # len -= half + 1
    jmp     .Lsearch
.Ldone:
    movq    %r9, (%r8,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lkey
    popq    %r12
    popq    %rbx
.Lret:
    ret
    .size lower_bound, .-lower_bound
