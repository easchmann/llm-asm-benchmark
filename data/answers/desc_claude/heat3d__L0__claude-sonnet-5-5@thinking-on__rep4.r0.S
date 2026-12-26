    .text
    .globl heat3d
    .type heat3d, @function

.macro BODY mv ad sb ml r
    \mv (%rsi,%r10,8), \r\()0
    \ad \r\()0, \r\()0, \r\()3
    lea (%rsi,%rbp), %rcx
    \mv (%rcx,%r10,8), \r\()1
    mov %rsi, %rcx
    sub %rbp, %rcx
    \mv (%rcx,%r10,8), \r\()2
    \sb \r\()3, \r\()1, \r\()1
    \ad \r\()2, \r\()1, \r\()1
    \ml \r\()15, \r\()1, \r\()1
    lea (%rsi,%rbx), %rcx
    \mv (%rcx,%r10,8), \r\()4
    mov %rsi, %rcx
    sub %rbx, %rcx
    \mv (%rcx,%r10,8), \r\()2
    \sb \r\()3, \r\()4, \r\()4
    \ad \r\()2, \r\()4, \r\()4
    \ml \r\()15, \r\()4, \r\()4
    \ad \r\()4, \r\()1, \r\()1
    \mv 8(%rsi,%r10,8), \r\()5
    \mv -8(%rsi,%r10,8), \r\()2
    \sb \r\()3, \r\()5, \r\()5
    \ad \r\()2, \r\()5, \r\()5
    \ml \r\()15, \r\()5, \r\()5
    \ad \r\()5, \r\()1, \r\()1
    \ad \r\()0, \r\()1, \r\()1
    \mv \r\()1, (%rdi,%r10,8)
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    lea (,%r13,8), %rbx
    mov %rbx, %rbp
    imul %r13, %rbp
    lea -1(%r13), %r11
    vbroadcastsd half(%rip), %ymm15
.Lt:
    test %r12, %r12
    jle .Lend
    mov %r14, %rax
    mov %r15, %rdx
    call .Lpass
    mov %r15, %rax
    mov %r14, %rdx
    call .Lpass
    dec %r12
    jmp .Lt
.Lend:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.Lpass:
    mov $1, %r8
.Li:
    mov $1, %r9
.Lj:
    mov %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    imul %rbx, %rcx
    lea (%rax,%rcx), %rsi
    lea (%rdx,%rcx), %rdi
    mov $1, %r10
.Lk4:
    lea 4(%r10), %rcx
    cmp %r11, %rcx
    jg .Lks
    BODY vmovupd, vaddpd, vsubpd, vmulpd, %ymm
    add $4, %r10
    jmp .Lk4
.Lks:
    cmp %r11, %r10
    jge .Lkd
    BODY vmovsd, vaddsd, vsubsd, vmulsd, %xmm
    inc %r10
    jmp .Lks
.Lkd:
    inc %r9
    cmp %r11, %r9
    jl .Lj
    inc %r8
    cmp %r11, %r8
    jl .Li
    ret

    .section .rodata
    .align 8
half:
    .double 0.125
    .section .note.GNU-stack,"",@progbits
