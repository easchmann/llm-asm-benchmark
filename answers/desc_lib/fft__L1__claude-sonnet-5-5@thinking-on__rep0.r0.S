    .text
    .globl fft
    .type fft,@function
fft:
    cmpq $1, %rdi
    jne 1f
    movups (%rdx), %xmm0
    movups %xmm0, (%rcx)
    ret
1:
    pushq %rbx
    pushq %r12
    movupd negboth(%rip), %xmm7
    movupd neglow(%rip), %xmm6
    leaq -1(%rdi), %r10          # mask
    movq %rdi, %r11
    shrq $1, %r11                # h
    movq %rdi, %r12
    shlq $4, %r12                # limit in bytes
    xorl %r8d, %r8d              # k
.Lk:
    xorpd %xmm0, %xmm0
    xorl %r9d, %r9d              # byte offset of x[j]
    xorl %eax, %eax              # m
.Lj:
    movq %rax, %rbx
    cmpq %r11, %rbx
    jae .Lneg
    shlq $4, %rbx
    movupd (%rsi,%rbx), %xmm2
    jmp .Lhave
.Lneg:
    subq %r11, %rbx
    shlq $4, %rbx
    movupd (%rsi,%rbx), %xmm2
    xorpd %xmm7, %xmm2
.Lhave:
    movupd (%rdx,%r9), %xmm3
    movapd %xmm3, %xmm4
    unpcklpd %xmm3, %xmm3        # (a,a)
    unpckhpd %xmm4, %xmm4        # (b,b)
    pshufd $0x4e, %xmm2, %xmm5   # (d,c)
    mulpd %xmm2, %xmm3           # (ac,ad)
    mulpd %xmm5, %xmm4           # (bd,bc)
    xorpd %xmm6, %xmm4           # (-bd,bc)
    addpd %xmm3, %xmm0
    addpd %xmm4, %xmm0
    addq %r8, %rax
    andq %r10, %rax
    addq $16, %r9
    cmpq %r12, %r9
    jb .Lj
    movq %r8, %rbx
    shlq $4, %rbx
    movupd %xmm0, (%rcx,%rbx)
    incq %r8
    cmpq %rdi, %r8
    jb .Lk
    popq %r12
    popq %rbx
    ret
    .size fft,.-fft

    .section .rodata
    .align 16
negboth:
    .quad 0x8000000000000000, 0x8000000000000000
neglow:
    .quad 0x8000000000000000, 0
    .section .note.GNU-stack,"",@progbits
