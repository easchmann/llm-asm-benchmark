    .text
    .globl mm3
    .type mm3, @function

# mmul: Z[M x N] = X[M x K] * Y[K x N]
# rdi=M, rsi=N, rdx=K, rcx=X, r8=Y, r9=Z
mmul:
    push %rbx
    push %r12
    push %r13
    mov %rsi, %r12
    shl $3, %r12            # N*8
    mov %rdx, %r13
    shl $3, %r13            # K*8
    xor %r10, %r10          # i
.Li:
    cmp %rdi, %r10
    jge .Ldone
    xor %r11, %r11          # j
.Lvec:
    lea 4(%r11), %rax
    cmp %rsi, %rax
    jg .Lscal
    vxorpd %ymm0, %ymm0, %ymm0
    lea (%r8,%r11,8), %rbx
    xor %rax, %rax
.Lkv:
    vbroadcastsd (%rcx,%rax,8), %ymm1
    vmulpd (%rbx), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add %r12, %rbx
    inc %rax
    cmp %rdx, %rax
    jne .Lkv
    vmovupd %ymm0, (%r9,%r11,8)
    add $4, %r11
    jmp .Lvec
.Lscal:
    cmp %rsi, %r11
    jge .Lnext
    vxorpd %xmm0, %xmm0, %xmm0
    lea (%r8,%r11,8), %rbx
    xor %rax, %rax
.Lks:
    vmovsd (%rcx,%rax,8), %xmm1
    vmulsd (%rbx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add %r12, %rbx
    inc %rax
    cmp %rdx, %rax
    jne .Lks
    vmovsd %xmm0, (%r9,%r11,8)
    inc %r11
    jmp .Lscal
.Lnext:
    add %r12, %r9
    add %r13, %rcx
    inc %r10
    jmp .Li
.Ldone:
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret

mm3:
    sub $56, %rsp
    mov %rdi, 0(%rsp)       # ni
    mov %rsi, 8(%rsp)       # nj
    mov %rcx, 16(%rsp)      # nl
    mov %r8, 48(%rsp)       # nm
    mov %r9, 24(%rsp)       # E
    mov 80(%rsp), %rax
    mov %rax, 32(%rsp)      # F
    mov 104(%rsp), %rax
    mov %rax, 40(%rsp)      # G
    # E = A*B
    mov 64(%rsp), %rcx      # A
    mov 72(%rsp), %r8       # B
    # rdi=ni, rsi=nj, rdx=nk, r9=E already
    call mmul
    # F = C*D
    mov 8(%rsp), %rdi       # nj
    mov 16(%rsp), %rsi      # nl
    mov 48(%rsp), %rdx      # nm
    mov 88(%rsp), %rcx      # C
    mov 96(%rsp), %r8       # D
    mov 32(%rsp), %r9       # F
    call mmul
    # G = E*F
    mov 0(%rsp), %rdi       # ni
    mov 16(%rsp), %rsi      # nl
    mov 8(%rsp), %rdx       # nj
    mov 24(%rsp), %rcx      # E
    mov 32(%rsp), %r8       # F
    mov 40(%rsp), %r9       # G
    call mmul
    add $56, %rsp
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
