    .text
    .globl trmm
    .type trmm, @function
# B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k*m+i] * B[k][j])
# Rows are processed in ascending i, so rows k > i are still original when read.
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    lea (,%rdi,8), %rax          # m*8
    lea (,%rsi,8), %rbx          # n*8
    mov %rcx, %r9                # pointer to row i of B
    xor %r8, %r8                 # i
    vbroadcastsd %xmm0, %ymm0
.Li:
    cmp %rdi, %r8
    jge .Ldone
    mov %r8, %r11
    inc %r11
    imul %rdi, %r11
    add %r8, %r11
    lea (%rdx,%r11,8), %r11      # &A[(i+1)*m + i]
    mov %r9, %r13
    add %rbx, %r13               # row k = i+1 of B
    lea 1(%r8), %r12             # k
.Lk:
    cmp %rdi, %r12
    jge .Lscale
    vbroadcastsd (%r11), %ymm1
    xor %r10, %r10
.Lj4:
    lea 4(%r10), %r14
    cmp %rsi, %r14
    jg .Ljt
    vmovupd (%r13,%r10,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%r9,%r10,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%r10,8)
    mov %r14, %r10
    jmp .Lj4
.Ljt:
    cmp %rsi, %r10
    jge .Lnext
    vmovsd (%r13,%r10,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r9,%r10,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%r10,8)
    inc %r10
    jmp .Ljt
.Lnext:
    add %rax, %r11
    add %rbx, %r13
    inc %r12
    jmp .Lk
.Lscale:
    xor %r10, %r10
.Ls4:
    lea 4(%r10), %r14
    cmp %rsi, %r14
    jg .Lst
    vmulpd (%r9,%r10,8), %ymm0, %ymm2
    vmovupd %ymm2, (%r9,%r10,8)
    mov %r14, %r10
    jmp .Ls4
.Lst:
    cmp %rsi, %r10
    jge .Lrow
    vmulsd (%r9,%r10,8), %xmm0, %xmm2
    vmovsd %xmm2, (%r9,%r10,8)
    inc %r10
    jmp .Lst
.Lrow:
    add %rbx, %r9
    inc %r8
    jmp .Li
.Ldone:
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
