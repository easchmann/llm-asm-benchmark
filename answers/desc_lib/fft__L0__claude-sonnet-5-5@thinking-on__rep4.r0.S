    .text
    .globl fft
    .type fft, @function
fft:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    bsrq %rdi, %r8            # bits (n is a power of 2, n >= 1)
    xorq %r9, %r9             # i
.Lbr_i:
    cmpq %rdi, %r9
    jge .Lbr_done
    movq %r9, %r10
    xorq %r11, %r11
    movq %r8, %rax
.Lbr_b:
    testq %rax, %rax
    jz .Lbr_store
    shlq $1, %r11
    movq %r10, %rbx
    andq $1, %rbx
    orq %rbx, %r11
    shrq $1, %r10
    decq %rax
    jmp .Lbr_b
.Lbr_store:
    movq %r9, %rbx
    shlq $4, %rbx
    movupd (%rdx,%rbx), %xmm0
    shlq $4, %r11
    movupd %xmm0, (%rcx,%r11)
    incq %r9
    jmp .Lbr_i
.Lbr_done:
    movq $2, %r9              # len
    movq %rdi, %r11
    shrq $1, %r11             # step = n/len
.Llen:
    cmpq %rdi, %r9
    jg .Lend
    movq %r9, %r10
    shrq $1, %r10             # half
    movq %r10, %r14
    shlq $4, %r14             # half*16 bytes
    xorq %r12, %r12           # s
.Ls:
    cmpq %rdi, %r12
    jge .Ls_done
    xorq %r13, %r13           # j
.Lj:
    cmpq %r10, %r13
    jge .Lj_done
    movq %r13, %rax
    imulq %r11, %rax
    shlq $4, %rax
    movupd (%rsi,%rax), %xmm0     # (wr, wi)
    movq %r12, %rbx
    addq %r13, %rbx
    shlq $4, %rbx
    addq %rcx, %rbx               # &a
    movupd (%rbx), %xmm1          # a
    movupd (%rbx,%r14), %xmm2     # b
    movapd %xmm0, %xmm3
    unpcklpd %xmm3, %xmm3         # (wr, wr)
    movapd %xmm0, %xmm4
    unpckhpd %xmm4, %xmm4         # (wi, wi)
    movapd %xmm3, %xmm5
    mulpd %xmm2, %xmm5            # (wr*br, wr*bi)
    movapd %xmm2, %xmm6
    shufpd $1, %xmm6, %xmm6       # (bi, br)
    mulpd %xmm4, %xmm6            # (wi*bi, wi*br)
    addsubpd %xmm6, %xmm5         # (tr, ti)
    movapd %xmm1, %xmm7
    addpd %xmm5, %xmm7
    subpd %xmm5, %xmm1
    movupd %xmm7, (%rbx)
    movupd %xmm1, (%rbx,%r14)
    incq %r13
    jmp .Lj
.Lj_done:
    addq %r9, %r12
    jmp .Ls
.Ls_done:
    shlq $1, %r9
    shrq $1, %r11
    jmp .Llen
.Lend:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
