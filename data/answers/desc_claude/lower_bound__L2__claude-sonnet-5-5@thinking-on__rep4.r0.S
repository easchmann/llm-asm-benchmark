    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    jle     .Ldone
    push    %rbx
    xor     %r9, %r9              # t = 0
.Lkey_loop:
    mov     (%rcx,%r9,8), %r10    # key
    xor     %r11, %r11            # base = 0
    mov     %rdi, %rax            # len = n
.Lsearch:
    cmp     $1, %rax
    jbe     .Lfinal
    mov     %rax, %rbx
    shr     $1, %rbx              # half = len/2
    sub     %rbx, %rax            # len -= half
    lea     -1(%r11,%rbx), %rbx   # rbx = base + half - 1
    cmp     %r10, (%rsi,%rbx,8)   # sorted[rbx] vs key
    jge     .Lsearch              # sorted >= key: keep base
    lea     1(%rbx), %r11         # base = base + half
    jmp     .Lsearch
.Lfinal:
    cmp     %r10, (%rsi,%r11,8)   # sorted[base] vs key
    setl    %bl
    movzbl  %bl, %ebx
    add     %rbx, %r11
    mov     %r11, (%r8,%r9,8)
    inc     %r9
    cmp     %rdx, %r9
    jb      .Lkey_loop
    pop     %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
