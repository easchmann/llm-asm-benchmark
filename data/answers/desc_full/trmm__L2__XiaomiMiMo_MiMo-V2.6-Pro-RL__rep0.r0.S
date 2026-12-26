# ---------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B);
#
# Computes  B <- alpha * A^T * B  in place.
#   A : m x m, row-major, unit lower triangular (only A[k][i], k > i, used)
#   B : m x n, row-major, overwritten with the result
#
# System V AMD64: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
# ---------------------------------------------------------------------

    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    test %rdi, %rdi
    jle .Ldone
    test %rsi, %rsi
    jle .Ldone

    vbroadcastsd %xmm0, %ymm15          # ymm15 = alpha (all 4 lanes)

    mov %rdi, %r12
    shl $3, %r12                        # r12 = 8*m   (A row stride, dst = k)
    mov %rsi, %r13
    shl $3, %r13                        # r13 = 8*n   (B row stride)

    mov %rsi, %r15
    and $-8, %r15                       # r15 = 8*(n/8)          columns, 8-wide blocks
    mov %rsi, %r14
    and $4, %r14                        # r14 = 0 or 4           columns, 4-wide block
    mov %rsi, %r8
    and $3, %r8                         # r8  = n mod 4          columns, scalar

    mov %rdi, %rax
    imul %rsi, %rax                     # m*n
    shl $3, %rax
    add %rcx, %rax
    mov %rax, %r9                       # r9  = B + 8*m*n   (end of B)

    mov %rdi, %rax
    imul %rdi, %rax                     # m*m
    shl $3, %rax
    add %rdx, %rax
    mov %rax, %r10                      # r10 = &A[m][0]   (column limit for i=0)

    mov %rdx, %r11                      # r11 = &A[i][i]   (i = 0)
    mov %rcx, %rbx                      # rbx = &B[i][0]   (i = 0)

    .p2align 4
.Li:                                    # -------- loop over rows i of B --------
    # acc = B[i][j] + sum_{k>i} A[k][i]*B[k][j] ; store alpha*acc
    # ---------------- 8 columns at a time ----------------
    test %r15, %r15
    jz .Lsetup4
    mov %rbx, %rsi                      # rsi = &B[i][j]
    lea (%rbx,%r15,8), %rbp             # end of the 8-column phase
.Lblk8:
    vmovupd (%rsi), %ymm0               # acc0 = B[i][j+0..3]
    vmovupd 32(%rsi), %ymm3             # acc1 = B[i][j+4..7]
    lea (%rsi,%r13), %rcx               # rcx = &B[i+1][j]
    lea (%r11,%r12), %rdx               # rdx = &A[i+1][i]
    cmp %r10, %rdx
    jnb .Lk8d                           # i == m-1 : no rows below
.Lk8:
    vbroadcastsd (%rdx), %ymm1          # ymm1 = A[k][i]
    vmovupd (%rcx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0          # acc0 += A[k][i]*B[k][j+0..3]
    vmovupd 32(%rcx), %ymm4
    vmulpd %ymm1, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3          # acc1 += A[k][i]*B[k][j+4..7]
    add %r12, %rdx
    add %r13, %rcx
    cmp %r10, %rdx
    jb .Lk8
.Lk8d:
    vmulpd %ymm15, %ymm0, %ymm0
    vmulpd %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm3, 32(%rsi)
    add $64, %rsi
    cmp %rbp, %rsi
    jb .Lblk8

    # ---------------- possibly one 4-column block ----------------
.Lsetup4:
    test %r14, %r14
    jz .Lsetup1
    lea (%rbx,%r15,8), %rsi
    lea (%rsi,%r14,8), %rbp
.Lblk4:
    vmovupd (%rsi), %ymm0
    lea (%rsi,%r13), %rcx
    lea (%r11,%r12), %rdx
    cmp %r10, %rdx
    jnb .Lk4d
.Lk4:
    vbroadcastsd (%rdx), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add %r12, %rdx
    add %r13, %rcx
    cmp %r10, %rdx
    jb .Lk4
.Lk4d:
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add $32, %rsi
    cmp %rbp, %rsi
    jb .Lblk4

    # ---------------- scalar columns (n mod 4) ----------------
.Lsetup1:
    test %r8, %r8
    jz .Lnext
    lea (%rbx,%r15,8), %rsi
    lea (%rsi,%r14,8), %rsi
    mov %r8, %rax
.Lcol1:
    vmovsd (%rsi), %xmm0
    lea (%rsi,%r13), %rcx
    lea (%r11,%r12), %rdx
    cmp %r10, %rdx
    jnb .Lk1d
.Lk1:
    vmovsd (%rdx), %xmm1
    vmulsd (%rcx), %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add %r12, %rdx
    add %r13, %rcx
    cmp %r10, %rdx
    jb .Lk1
.Lk1d:
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    dec %rax
    jnz .Lcol1

.Lnext:
    add %r13, %rbx                      # next row of B
    add %r12, %r11                      # &A[i][i] -> &A[i+1][i]
    add $8, %r11                        # -> &A[i+1][i+1]
    add $8, %r10                        # &A[m][i] -> &A[m][i+1]
    cmp %r9, %rbx
    jb .Li

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    vzeroupper
    ret
    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
