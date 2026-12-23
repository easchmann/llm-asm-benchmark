    .text
    .globl fft
    .type fft, @function
fft:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # compute bits -> r9
    xorq %r9, %r9
    movq $1, %r8
.Lbits:
    cmpq %rdi, %r8
    jge .Lbitsdone
    shlq $1, %r8
    incq %r9
    jmp .Lbits
.Lbitsdone:
    xorq %r8, %r8
.Lrev:
    cmpq %rdi, %r8
    jge .Lrevdone
    xorq %r10, %r10
    movq %r8, %r11
    movq %r9, %rax
.Lrbit:
    testq %rax, %rax
    jz .Lrbitdone
    shlq $1, %r10
    movq %r11, %rbx
    andq $1, %rbx
    orq %rbx, %r10
    shrq $1, %r11
    decq %rax
    jmp .Lrbit
.Lrbitdone:
    movq %r8, %r11
    shlq $4, %r11
    movups (%rdx,%r11), %xmm0
    shlq $4, %r10
    movups %xmm0, (%rcx,%r10)
    incq %r8
    jmp .Lrev
.Lrevdone:

    movq $2, %r8
    movq %rdi, %r10
    shrq $1, %r10            # step
.Llen:
    cmpq %rdi, %r8
    jg .Lend
    movq %r8, %r9
    shrq $1, %r9             # half
    movq %r9, %r14
    shlq $4, %r14            # half*16
    movq %r10, %r13
    shlq $4, %r13            # step*16
    xorq %r11, %r11
.Ls:
    cmpq %rdi, %r11
    jge .Lnextlen
    movq %r11, %rbx
    shlq $4, %rbx
    addq %rcx, %rbx
    xorq %r12, %r12
    xorq %rax, %rax
.Lj:
    cmpq %r9, %rax
    jge .Lnexts
    movsd (%rsi,%r12), %xmm0
    movsd 8(%rsi,%r12), %xmm1
    movsd (%rbx,%r14), %xmm2
    movsd 8(%rbx,%r14), %xmm3
    movapd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4       # tr
    mulsd %xmm3, %xmm0
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0       # ti
    movsd (%rbx), %xmm6
    movsd 8(%rbx), %xmm7
    movapd %xmm6, %xmm2
    subsd %xmm4, %xmm2
    movsd %xmm2, (%rbx,%r14)
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rbx)
    movapd %xmm7, %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, 8(%rbx,%r14)
    addsd %xmm0, %xmm7
    movsd %xmm7, 8(%rbx)
    addq $16, %rbx
    addq %r13, %r12
    incq %rax
    jmp .Lj
.Lnexts:
    addq %r8, %r11
    jmp .Ls
.Lnextlen:
    shlq $1, %r8
    shrq $1, %r10
    jmp .Llen
.Lend:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
