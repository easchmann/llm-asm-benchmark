    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
.Lkey_loop:
    movq    (%rcx), %r10            # key
    xor     %r11d, %r11d            # base index = 0
    movq    %rdi, %rax              # len = n
.Lsearch:
    test    %rax, %rax
    jle     .Lstore
    movq    %rax, %r9
    shrq    $1, %r9                 # half
    leaq    (%r11,%r9), %rbx        # mid = base + half
    movq    (%rsi,%rbx,8), %rbx     # sorted[mid]
    cmpq    %r10, %rbx              # sorted[mid] - key
    jl      .Lgo_right
    movq    %r9, %rax               # len = half
    jmp     .Lsearch
.Lgo_right:
    leaq    1(%r11,%r9), %r11       # base = base + half + 1
    subq    %r9, %rax
    decq    %rax                    # len = len - half - 1
    jmp     .Lsearch
.Lstore:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop
    popq    %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
