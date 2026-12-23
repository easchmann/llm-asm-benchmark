    .text
    .globl fft
    .type fft, @function
fft:
    push %r12
    push %r13
    push %r14
    # rdi=n, rsi=tw, rdx=x, rcx=y
    xor %r8d, %r8d            # bits
    mov $1, %r9d
.Lbits:
    cmp %rdi, %r9
    jge .Lbits_done
    add %r9, %r9
    inc %r8
    jmp .Lbits
.Lbits_done:
    xor %r9d, %r9d            # i
.Lbr_i:
    cmp %rdi, %r9
    jge .Lbr_done
    mov %r9, %r11
    xor %r10d, %r10d
    mov %r8, %rax
    test %rax, %rax
    jz .Lbr_st
.Lbr_b:
    shr $1, %r11
    adc %r10, %r10
    dec %rax
    jnz .Lbr_b
.Lbr_st:
    shl $4, %r10
    mov %r9, %r11
    shl $4, %r11
    movups (%rdx,%r11), %xmm0
    movups %xmm0, (%rcx,%r10)
    inc %r9
    jmp .Lbr_i
.Lbr_done:
    mov $2, %r8d              # len
    mov %rdi, %r10
    shr $1, %r10              # step = n/len
.Llen:
    cmp %rdi, %r8
    jg .Lend
    mov %r8, %r9
    shr $1, %r9               # half
    mov %r9, %r14
    shl $4, %r14              # half bytes
    mov %r10, %r11
    shl $4, %r11              # twiddle stride bytes
    xor %eax, %eax            # s
.Ls:
    cmp %rdi, %rax
    jge .Ls_done
    mov %rax, %r13
    shl $4, %r13
    add %rcx, %r13            # a pointer
    mov %rsi, %r12            # tw pointer
    xor %edx, %edx            # j
.Lj:
    cmp %r9, %rdx
    jge .Lj_done
    movsd (%r12), %xmm0
    movsd 8(%r12), %xmm1
    unpcklpd %xmm0, %xmm0
    unpcklpd %xmm1, %xmm1
    movupd (%r13,%r14), %xmm2
    movapd %xmm2, %xmm4
    shufpd $1, %xmm4, %xmm4
    mulpd %xmm0, %xmm2        # [wr*b0, wr*b1]
    mulpd %xmm1, %xmm4        # [wi*b1, wi*b0]
    addsubpd %xmm4, %xmm2     # [tr, ti]
    movupd (%r13), %xmm5
    movapd %xmm5, %xmm6
    addpd %xmm2, %xmm5
    subpd %xmm2, %xmm6
    movupd %xmm5, (%r13)
    movupd %xmm6, (%r13,%r14)
    add $16, %r13
    add %r11, %r12
    inc %rdx
    jmp .Lj
.Lj_done:
    add %r8, %rax
    jmp .Ls
.Ls_done:
    add %r8, %r8
    shr $1, %r10
    jmp .Llen
.Lend:
    pop %r14
    pop %r13
    pop %r12
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
