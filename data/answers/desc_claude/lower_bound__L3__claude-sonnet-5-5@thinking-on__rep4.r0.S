    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
    movq    %rdx, %rbx              # rbx = q
    xorl    %r9d, %r9d              # r9 = i
.Lkey:
    movq    (%rcx,%r9,8), %r10      # r10 = key
    xorl    %eax, %eax              # rax = lo
    movq    %rdi, %r11              # r11 = hi
.Lsearch:
    cmpq    %r11, %rax
    jge     .Lstore
    leaq    (%rax,%r11), %rdx       # lo + hi
    shrq    $1, %rdx                # mid (lo+hi < 2^63 since n is small enough)
    cmpq    %r10, (%rsi,%rdx,8)     # sorted[mid] vs key
    jl      .Lright                 # sorted[mid] < key
    movq    %rdx, %r11              # hi = mid
    jmp     .Lsearch
.Lright:
    leaq    1(%rdx), %rax           # lo = mid + 1
    jmp     .Lsearch
.Lstore:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rbx, %r9
    jl      .Lkey
    popq    %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
