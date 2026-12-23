# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# SysV: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
#
# Computes the lower triangle (j <= i) of C:
#   C[i,j] = (C[i,j]*beta) + sum_k (alpha*A[i,k]) * A[j,k]
# Evaluation order per element matches the reference exactly (no FMA).

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle   .Lret

    unpcklpd %xmm1, %xmm1          # xmm1 = {beta, beta}

    xorl  %r8d, %r8d               # i = 0
.Li:
    movq  %r8, %r9
    imulq %rdi, %r9                # r9 = i*n
    leaq  (%rdx,%r9,8), %r10       # r10 = &C[i*n]

    movq  %r8, %r11
    imulq %rsi, %r11               # r11 = i*m
    leaq  (%rcx,%r11,8), %r11      # r11 = &A[i*m]

    xorl  %r12d, %r12d             # j = 0
.Lj:
    cmpq  %r8, %r12
    jg    .Lnexti                  # j > i: row finished

    leaq  1(%r12), %rax
    cmpq  %r8, %rax
    jg    .Ltail                   # j+1 > i: only j == i remains

    # ---- pair: j and j+1 ----
    movq  %r12, %rax
    imulq %rsi, %rax
    leaq  (%rcx,%rax,8), %r14      # r14 = &A[j*m]
    leaq  (%r14,%rsi,8), %r13      # r13 = &A[(j+1)*m]

    movsd  (%r10,%r12,8), %xmm2    # xmm2 = {C[i,j], ...}
    movhpd 8(%r10,%r12,8), %xmm2   # xmm2 = {C[i,j], C[i,j+1]}
    mulpd  %xmm1, %xmm2            # *= beta

    xorl  %r15d, %r15d             # k = 0
.Lkp:
    cmpq  %rsi, %r15
    jge   .Lkp_done
    movsd (%r11,%r15,8), %xmm3     # A[i,k]
    mulsd %xmm0, %xmm3             # t = alpha*A[i,k]
    unpcklpd %xmm3, %xmm3          # {t, t}
    movsd  (%r14,%r15,8), %xmm4    # A[j,k]
    movhpd (%r13,%r15,8), %xmm4    # {A[j,k], A[j+1,k]}
    mulpd  %xmm3, %xmm4            # {t*A[j,k], t*A[j+1,k]}
    addpd  %xmm4, %xmm2
    incq  %r15
    jmp   .Lkp
.Lkp_done:
    movsd  %xmm2, (%r10,%r12,8)
    movhpd %xmm2, 8(%r10,%r12,8)
    addq  $2, %r12
    jmp   .Lj

    # ---- tail: j == i ----
.Ltail:
    movq  %r12, %rax
    imulq %rsi, %rax
    leaq  (%rcx,%rax,8), %r14      # r14 = &A[j*m] (j == i)

    movsd (%r10,%r12,8), %xmm2
    mulsd %xmm1, %xmm2             # *= beta

    xorl  %r15d, %r15d
.Lkt:
    cmpq  %rsi, %r15
    jge   .Lkt_done
    movsd (%r11,%r15,8), %xmm3     # A[i,k]
    mulsd %xmm0, %xmm3             # t = alpha*A[i,k]
    movsd (%r14,%r15,8), %xmm4     # A[j,k]
    mulsd %xmm3, %xmm4             # t*A[j,k]
    addsd %xmm4, %xmm2
    incq  %r15
    jmp   .Lkt
.Lkt_done:
    movsd %xmm2, (%r10,%r12,8)

.Lnexti:
    incq  %r8
    cmpq  %rdi, %r8
    jl    .Li

.Lret:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
