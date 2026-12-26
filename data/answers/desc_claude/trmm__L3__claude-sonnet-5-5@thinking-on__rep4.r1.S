    .text
    .globl trmm
    .type trmm, @function
# B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
trmm:
    push %r12
    push %r13
    push %r14
    push %r15
    lea (,%rsi,8), %r10        # row stride of B in bytes
    lea (,%rdi,8), %r13        # row stride of A in bytes
    mov %rsi, %r15
    and $-4, %r15              # n rounded down to multiple of 4
    vbroadcastsd %xmm0, %ymm4  # alpha in all lanes
    mov %rcx, %r9              # pointer to row i of B
    xor %r8d, %r8d             # i = 0
.Li:
    cmp %rdi, %r8
    jge .Ldone
    xor %r14d, %r14d           # j = 0
.Lj4:
    cmp %r15, %r14
    jge .Lt
    vmovupd (%r9,%r14,8), %ymm2
    lea (%rdx,%r8,8), %rax
    add %r13, %rax             # &A[(i+1)*m + i]
    lea (%r9,%r10), %r12       # row i+1 of B
    lea 1(%r8), %r11
.Lk4:
    cmp %rdi, %r11
    jge .Ls4
    vbroadcastsd (%rax), %ymm1
    vmulpd (%r12,%r14,8), %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add %r13, %rax
    add %r10, %r12
    inc %r11
    jmp .Lk4
.Ls4:
    vmulpd %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%r14,8)
    add $4, %r14
    jmp .Lj4
.Lt:
    cmp %rsi, %r14
    jge .Lnext
    vmovsd (%r9,%r14,8), %xmm2
    lea (%rdx,%r8,8), %rax
    add %r13, %rax
    lea (%r9,%r10), %r12
    lea 1(%r8), %r11
.Lk1:
    cmp %rdi, %r11
    jge .Ls1
    vmovsd (%rax), %xmm1
    vmulsd (%r12,%r14,8), %xmm1, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add %r13, %rax
    add %r10, %r12
    inc %r11
    jmp .Lk1
.Ls1:
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%r14,8)
    inc %r14
    jmp .Lt
.Lnext:
    add %r10, %r9
    inc %r8
    jmp .Li
.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
