    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    jle     .Ldone
    push    %rbx
    mov     %rdx, %r9               # remaining keys
.Lkey:
    mov     (%rcx), %r10            # key
    xor     %r11d, %r11d            # base = 0
    mov     %rdi, %rax              # len = n
    cmp     $1, %rax
    jbe     .Lfinal
.Lloop:
    mov     %rax, %rdx
    shr     $1, %rdx                # half (rdx)
    lea     -1(%r11,%rdx), %rbx     # probe index
    mov     (%rsi,%rbx,8), %rbx     # sorted[probe]
    cmp     %r10, %rbx              # sorted[probe] - key
    lea     (%r11,%rdx), %rbx       # candidate base (lea keeps flags)
    cmovl   %rbx, %r11              # if sorted[probe] < key: base += half
    sub     %rdx, %rax              # len -= half
    cmp     $1, %rax
    ja      .Lloop
.Lfinal:
    cmp     (%rsi,%r11,8), %r10     # key - sorted[base]
    setg    %dl                     # sorted[base] < key
    movzbl  %dl, %edx
    add     %rdx, %r11
    mov     %r11, (%r8)
    add     $8, %rcx
    add     $8, %r8
    dec     %r9
    jnz     .Lkey
    pop     %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
