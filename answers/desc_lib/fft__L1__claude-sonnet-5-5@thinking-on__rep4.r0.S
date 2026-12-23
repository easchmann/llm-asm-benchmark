    .text
    .globl fft
    .type fft, @function
fft:
    cmpq $1, %rdi
    jne .Lgo
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rcx)
    ret
.Lgo:
    movq %rdi, %r11
    shrq $1, %r11            # half = n/2
    xorl %r8d, %r8d          # k = 0
.Lk:
    xorpd %xmm0, %xmm0       # acc
    xorl %r10d, %r10d        # m = 0
    xorl %r9d, %r9d          # j = 0
.Lj:
    movq %r9, %rax
    shlq $4, %rax
    movupd (%rdx,%rax), %xmm2     # (xr, xi)
    movapd %xmm2, %xmm3
    movddup %xmm2, %xmm2          # (xr, xr)
    unpckhpd %xmm3, %xmm3         # (xi, xi)
    movq %r10, %rax
    cmpq %r11, %rax
    jae .Lneg
    shlq $4, %rax
    movupd (%rsi,%rax), %xmm1     # (wr, wi)
    movapd %xmm1, %xmm4
    mulpd %xmm2, %xmm4            # (xr wr, xr wi)
    shufpd $1, %xmm1, %xmm1       # (wi, wr)
    mulpd %xmm3, %xmm1            # (xi wi, xi wr)
    addsubpd %xmm1, %xmm4         # (xr wr - xi wi, xr wi + xi wr)
    addpd %xmm4, %xmm0
    jmp .Lnext
.Lneg:
    subq %r11, %rax
    shlq $4, %rax
    movupd (%rsi,%rax), %xmm1
    movapd %xmm1, %xmm4
    mulpd %xmm2, %xmm4
    shufpd $1, %xmm1, %xmm1
    mulpd %xmm3, %xmm1
    addsubpd %xmm1, %xmm4
    subpd %xmm4, %xmm0
.Lnext:
    addq %r8, %r10
    cmpq %rdi, %r10
    jb .Lok
    subq %rdi, %r10
.Lok:
    incq %r9
    cmpq %rdi, %r9
    jne .Lj
    movq %r8, %rax
    shlq $4, %rax
    movupd %xmm0, (%rcx,%rax)
    incq %r8
    cmpq %rdi, %r8
    jne .Lk
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
