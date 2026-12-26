    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
    xorl    %r9d, %r9d              # t = 0
.Louter:
    movq    (%rcx,%r9,8), %r10      # key
    xorl    %eax, %eax              # lo = 0
    movq    %rdi, %r11              # hi = n
.Linner:
    cmpq    %r11, %rax
    jge     .Lstore
    movq    %r11, %rbx
    subq    %rax, %rbx              # hi - lo
    shrq    $1, %rbx                # (hi - lo) / 2
    addq    %rax, %rbx              # mid
    cmpq    %r10, (%rsi,%rbx,8)     # sorted[mid] vs key
    jl      .Lless                  # sorted[mid] < key
    movq    %rbx, %r11              # hi = mid
    jmp     .Linner
.Lless:
    leaq    1(%rbx), %rax           # lo = mid + 1
    jmp     .Linner
.Lstore:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Louter
    popq    %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
