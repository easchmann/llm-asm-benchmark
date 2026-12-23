    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx
    movq    %rcx, %r9           # r9 = keys
    xorl    %ecx, %ecx          # rcx = t
.Louter:
    cmpq    %rdx, %rcx
    jge     .Ldone
    movq    (%r9,%rcx,8), %r10  # key
    xorl    %eax, %eax          # lo
    movq    %rdi, %r11          # len
.Linner:
    testq   %r11, %r11
    jle     .Lstore
    movq    %r11, %rbx
    shrq    $1, %rbx            # half
    addq    %rax, %rbx          # mid = lo + half
    cmpq    %r10, (%rsi,%rbx,8) # sorted[mid] - key
    jl      .Lless
    shrq    $1, %r11            # len = half
    jmp     .Linner
.Lless:
    leaq    1(%rbx), %rax       # lo = mid + 1
    movq    %r11, %rbx
    shrq    $1, %rbx
    subq    %rbx, %r11
    decq    %r11                # len = len - half - 1
    jmp     .Linner
.Lstore:
    movq    %rax, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Louter
.Ldone:
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
