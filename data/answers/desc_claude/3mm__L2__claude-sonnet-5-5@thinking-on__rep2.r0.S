    .text
    .globl mm3
    .type mm3, @function

# MM: rdi=M, rsi=N, rdx=K, r8=OUT, r9=X, r10=Y   (OUT = X*Y, row-major)
# Clobbers rax, rcx, rbx, r8, r9, r11, ymm0-2. Uses 8(%rsp) as scratch.
.macro MM
    mov %rsi, %rax
    and $-4, %rax
    mov %rax, 8(%rsp)
    mov %rdi, %rax
1:
    vxorpd %ymm2, %ymm2, %ymm2
    xor %r11d, %r11d
2:
    cmp 8(%rsp), %r11
    jae 3f
    vmovupd %ymm2, (%r8,%r11,8)
    add $4, %r11
    jmp 2b
3:
    cmp %rsi, %r11
    jae 4f
    vmovsd %xmm2, (%r8,%r11,8)
    inc %r11
    jmp 3b
4:
    mov %rdx, %rcx
    mov %r10, %rbx
5:
    test %rcx, %rcx
    jz 9f
    vbroadcastsd (%r9), %ymm0
    xor %r11d, %r11d
6:
    cmp 8(%rsp), %r11
    jae 7f
    vmovupd (%rbx,%r11,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r8,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r11,8)
    add $4, %r11
    jmp 6b
7:
    cmp %rsi, %r11
    jae 8f
    vmovsd (%rbx,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r8,%r11,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%r11,8)
    inc %r11
    jmp 7b
8:
    add $8, %r9
    lea (%rbx,%rsi,8), %rbx
    dec %rcx
    jmp 5b
9:
    lea (%r8,%rsi,8), %r8
    dec %rax
    jnz 1b
.endm

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    # stack args: A=72 B=80 F=88 C=96 D=104 G=112
    mov %r9, 0(%rsp)        # E
    mov %r8, %rbp           # nm
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # nl

    # E = A*B  (ni x nj, K=nk)
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov 0(%rsp), %r8
    mov 72(%rsp), %r9
    mov 80(%rsp), %r10
    MM

    # F = C*D  (nj x nl, K=nm)
    mov %r13, %rdi
    mov %r15, %rsi
    mov %rbp, %rdx
    mov 88(%rsp), %r8
    mov 96(%rsp), %r9
    mov 104(%rsp), %r10
    MM

    # G = E*F  (ni x nl, K=nj)
    mov %r12, %rdi
    mov %r15, %rsi
    mov %r13, %rdx
    mov 112(%rsp), %r8
    mov 0(%rsp), %r9
    mov 88(%rsp), %r10
    MM

    vzeroupper
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
