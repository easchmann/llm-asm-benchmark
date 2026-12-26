    .text
    .globl  trmm
    .type   trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# B[i][j] = alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
# Row i reads only rows k > i, so a forward i-loop is safe in-place.
#
# Register allocation:
#   r13 = 8*n        (B row stride, bytes)
#   r14 = 8*m        (A stride down one row of a column, bytes)
#   r15 = n & -4     (vector column limit, elements)
#   ymm0 = alpha x4  (xmm0 keeps scalar alpha)
#   r8  = i
#   r10 = &B[i][0]
#   r11 = &A[i+1][i]
#   rbx = &B[i+1][0]
#   r12 = j (element index)
#   r9 = kcnt = m-i-1, rax = &A[k][i], rbp = &B[k][0]
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rsi,8), %r13        # r13 = 8*n
    leaq    0(,%rdi,8), %r14        # r14 = 8*m
    movq    %rsi, %r15
    andq    $-4, %r15               # r15 = n & -4
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha in all 4 lanes

    xorl    %r8d, %r8d              # i = 0
    movq    %rcx, %r10              # r10 = &B[0][0]
    leaq    (%rdx,%r14), %r11       # r11 = &A[1][0]
    leaq    (%rcx,%r13), %rbx       # rbx = &B[1][0]

.Lrow_loop:
    xorl    %r12d, %r12d            # j = 0

    /* ---------- vector columns: 4 doubles per iteration ---------- */
.Lvec_test:
    cmpq    %r15, %r12
    jae     .Ltail_test             # j >= n&-4: vector part done

    vmovupd (%r10,%r12,8), %ymm1    # acc = B[i][j..j+3] (unit diag: 1*B[i])
    movq    %rdi, %r9
    subq    %r8, %r9
    decq    %r9                     # kcnt = m - i - 1
    movq    %r11, %rax              # rax = &A[k][i], k = i+1
    movq    %rbx, %rbp              # rbp = &B[k][0], k = i+1
    testq   %r9, %r9
    jz      .Lvec_store             # last row has no k terms
.Lvec_k_loop:
    vbroadcastsd (%rax), %ymm2      # ymm2 = A[k][i] x4
    vmovupd (%rbp,%r12,8), %ymm3    # ymm3 = B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # A[k][i] * B[k][j..j+3]
    vaddpd  %ymm3, %ymm1, %ymm1     # acc += ...
    addq    %r14, %rax              # k++ : A += 8*m
    addq    %r13, %rbp              #       B += 8*n
    decq    %r9
    jnz     .Lvec_k_loop
.Lvec_store:
    vmulpd  %ymm0, %ymm1, %ymm1     # acc *= alpha
    vmovupd %ymm1, (%r10,%r12,8)    # B[i][j..j+3] = acc
    addq    $4, %r12
    jmp     .Lvec_test

    /* ---------- scalar tail columns: j, at most 3 ---------- */
.Ltail_test:
    cmpq    %rsi, %r12
    jae     .Lrow_end               # j >= n: row done

    vmovsd  (%r10,%r12,8), %xmm1    # acc = B[i][j]
    movq    %rdi, %r9
    subq    %r8, %r9
    decq    %r9                     # kcnt = m - i - 1
    movq    %r11, %rax
    movq    %rbx, %rbp
    testq   %r9, %r9
    jz      .Ltail_store
.Ltail_k_loop:
    vmovsd  (%rax), %xmm2           # xmm2 = A[k][i]
    vmulsd  (%rbp,%r12,8), %xmm2, %xmm2  # A[k][i] * B[k][j]
    vaddsd  %xmm2, %xmm1, %xmm1     # acc += ...
    addq    %r14, %rax
    addq    %r13, %rbp
    decq    %r9
    jnz     .Ltail_k_loop
.Ltail_store:
    vmulsd  %xmm0, %xmm1, %xmm1     # acc *= alpha
    vmovsd  %xmm1, (%r10,%r12,8)    # B[i][j] = acc
    incq    %r12
    jmp     .Ltail_test

    /* ---------- advance to next row ---------- */
.Lrow_end:
    incq    %r8                     # i++
    addq    %r13, %r10              # r10 = &B[i][0]
    addq    %r14, %r11              # r11 = &A[i+1][i]: down one row ...
    addq    $8, %r11                #                   ... right one column
    addq    %r13, %rbx              # rbx = &B[i+1][0]
    cmpq    %rdi, %r8
    jb      .Lrow_loop              # while (i < m)

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
