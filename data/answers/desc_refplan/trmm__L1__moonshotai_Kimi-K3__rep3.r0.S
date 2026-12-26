    .text
    .globl  trmm
    .type   trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
# Rows processed in increasing i, so rows k > i are still original when read.
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha in all 4 lanes (xmm0 low = alpha)

    movq    %rsi, %r12
    andq    $-4, %r12             # r12 = n rounded down to a multiple of 4
    leaq    (,%rdi,8), %r13       # r13 = 8*m   (A row stride in bytes)
    leaq    (,%rsi,8), %r14       # r14 = 8*n   (B row stride in bytes)

    xorq    %r9, %r9              # r9  = i = 0
    movq    %rcx, %r8             # r8  = &B[i][0]

.Lrow:
    cmpq    %rdi, %r9
    jge     .Ldone

    # ---- accumulate sum over k = i+1 .. m-1 into row i of B ----
    leaq    1(%r9), %r11          # r11 = k = i+1
    leaq    (%r8,%r14), %r10      # r10 = &B[k][0]
    movq    %r11, %rax
    imulq   %rdi, %rax            # k*m
    addq    %r9, %rax             # k*m + i
    leaq    (%rdx,%rax,8), %rax   # rax = &A[k][i]

.Lk:
    cmpq    %rdi, %r11
    jge     .Lscale

    vbroadcastsd (%rax), %ymm2    # ymm2 = A[k][i] broadcast (xmm2 low = A[k][i])

    xorq    %rbx, %rbx            # j = 0
.Lkvec:                           # vector part: 4 columns at a time
    cmpq    %r12, %rbx
    jge     .Lksc
    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lkvec
.Lksc:                            # scalar tail
    cmpq    %rsi, %rbx
    jge     .Lknext
    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lksc
.Lknext:
    addq    %r13, %rax            # &A[k+1][i]
    addq    %r14, %r10            # &B[k+1][0]
    incq    %r11
    jmp     .Lk

    # ---- scale row i of B by alpha ----
.Lscale:
    xorq    %rbx, %rbx            # j = 0
.Lsvec:
    cmpq    %r12, %rbx
    jge     .Lssc
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lsvec
.Lssc:
    cmpq    %rsi, %rbx
    jge     .Lsnext
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lssc
.Lsnext:
    addq    %r14, %r8             # &B[i+1][0]
    incq    %r9
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm
