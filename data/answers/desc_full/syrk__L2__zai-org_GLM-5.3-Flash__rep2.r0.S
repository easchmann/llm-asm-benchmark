# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   C = alpha*A*A^T + beta*C restricted to the lower triangle (j <= i) of C.
#   C is n x n, A is n x m, both row-major. Entries of C above (and not on)
#   the diagonal are left untouched.
#
# System V AMD64: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx.

    .text
    .globl syrk
    .type  syrk, @function
    .align 16
syrk:
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq    %rdi, %r14              # r14 = n
    movq    %rsi, %r15              # r15 = m
    vmovapd %xmm0, %xmm8            # xmm8 = alpha
    vmovapd %xmm1, %xmm9            # xmm9 = beta
    movq    %rdx, %r9               # r9  = &C[i][0], advance by 8*n per row
    movq    %rcx, %r10              # r10 = &A[i][0], advance by 8*m per row
    leaq    (,%r15,8), %rbp         # rbp = 8*m (bytes per row of A)

    # r12 = 1 if beta == 0.0 (also true for -0.0, false for NaN)
    vxorps  %xmm5, %xmm5, %xmm5
    vucomisd %xmm9, %xmm5           # compare 0.0 against beta
    sete    %r12b                   # ZF set if equal (or unordered)
    setnp   %r13b                   # PF clear if ordered (not NaN)
    andb    %r13b, %r12b
    movzbq  %r12b, %r12             # r12 = (beta == 0.0) ? 1 : 0

    xorl    %r8d, %r8d              # i = 0
.Lrow:
    movq    %r8, %r11               # j = i (counts down to 0)
    movq    %r10, %rax              # rax = &A[j][0], rewinds one row per j
.Lcol:
    # dot = A[i,:] . A[j,:]
    movq    %rax, %rdx              # rdx = &A[j][0]
    movq    %r10, %rdi              # rdi = &A[i][0]
    movq    %r15, %rsi              # count = m
    vxorps  %ymm3, %ymm3, %ymm3     # 4-wide accumulator
    vxorps  %xmm4, %xmm4, %xmm4     # scalar accumulator (tail)
    jmp     .Lchk4
.Lvec4:
    vmovupd (%rdi), %ymm0
    vmulpd  (%rdx), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $32, %rdi
    addq    $32, %rdx
    subq    $4, %rsi
.Lchk4:
    cmpq    $4, %rsi
    jae     .Lvec4
    testq   %rsi, %rsi
    jz      .Lhadd
.Lscl:
    vmovsd  (%rdi), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $8, %rdi
    addq    $8, %rdx
    decq    %rsi
    jnz     .Lscl
.Lhadd:
    vextractf128 $1, %ymm3, %xmm0   # high pair of accumulator
    vhaddpd %xmm0, %xmm3, %xmm5     # [d0+d1, d2+d3]
    vhaddpd %xmm5, %xmm5, %xmm5     # full dot product in lane 0
    vaddsd  %xmm4, %xmm5, %xmm5     # add scalar-tail partial sum
    vmulsd  %xmm5, %xmm8, %xmm5     # alpha * dot

    testq   %r12, %r12
    jnz     .Lput                   # beta == 0: skip reading C (NaN-safe)
    vmulsd  (%r9,%r11,8), %xmm9, %xmm0   # beta * C[i][j]
    vaddsd  %xmm0, %xmm5, %xmm5
.Lput:
    vmovsd  %xmm5, (%r9,%r11,8)     # C[i][j] = result

    subq    %rbp, %rax              # A row above (row j-1)
    decq    %r11                    # j--
    jns     .Lcol

    addq    %rbp, %r10              # next row of A
    leaq    (%r9,%r14,8), %r9       # next row of C
    incq    %r8                     # i++
    cmpq    %r14, %r8
    jb      .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size syrk, .-syrk
