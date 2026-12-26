    .text
    .globl fft
    .type fft, @function
fft:
    push %rbx
    push %r12
    push %r13
    # rdi=n, rsi=tw, rdx=x, rcx=y
    xor %r8d, %r8d
    mov $1, %eax
1:  cmp %rdi, %rax
    jge 2f
    add %rax, %rax
    inc %r8
    jmp 1b
2:  xor %r9d, %r9d
3:  cmp %rdi, %r9
    jge 6f
    mov %r9, %r11
    xor %eax, %eax
    mov %r8, %r10
4:  test %r10, %r10
    jz 5f
    mov %r11, %rbx
    and $1, %ebx
    shr $1, %r11
    lea (%rbx,%rax,2), %rax
    dec %r10
    jmp 4b
5:  mov %r9, %rbx
    shl $4, %rbx
    movups (%rdx,%rbx), %xmm0
    shl $4, %rax
    movups %xmm0, (%rcx,%rax)
    inc %r9
    jmp 3b
6:  mov $2, %r8d
    mov %rdi, %r12
    shr $1, %r12            # step = n/len
7:  cmp %rdi, %r8
    jg 20f
    mov %r8, %r9
    shr $1, %r9             # half
    mov %r9, %rbx
    shl $4, %rbx            # half bytes
    mov %r12, %r13
    shl $4, %r13            # tw stride bytes
    xor %r11d, %r11d
    mov %rcx, %rax
8:  cmp %rdi, %r11
    jge 11f
    mov %r9, %r10
    mov %rsi, %rdx
9:  test %r10, %r10
    jz 10f
    vmovupd (%rdx), %xmm0
    vmovupd (%rax), %xmm4
    vmovupd (%rax,%rbx), %xmm1
    vmovddup %xmm0, %xmm2
    vpermilpd $3, %xmm0, %xmm3
    vpermilpd $1, %xmm1, %xmm5
    vmulpd %xmm2, %xmm1, %xmm2
    vmulpd %xmm3, %xmm5, %xmm3
    vaddsubpd %xmm3, %xmm2, %xmm2
    vsubpd %xmm2, %xmm4, %xmm6
    vaddpd %xmm2, %xmm4, %xmm4
    vmovupd %xmm6, (%rax,%rbx)
    vmovupd %xmm4, (%rax)
    add $16, %rax
    add %r13, %rdx
    dec %r10
    jmp 9b
10: add %rbx, %rax
    add %r8, %r11
    jmp 8b
11: shl $1, %r8
    shr $1, %r12
    jmp 7b
20: pop %r13
    pop %r12
    pop %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
