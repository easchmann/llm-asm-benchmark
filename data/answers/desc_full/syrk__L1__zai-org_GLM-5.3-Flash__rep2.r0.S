# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for the lower triangle (including diagonal) of the n x n row-major
# matrix C:
#     C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# Entries above the diagonal are left untouched.
#
# System V AMD64 ABI: n -> rdi, m -> rsi, alpha -> xmm0, beta -> xmm1,
#                     C -> rdx, A -> rcx
#
# Uses AVX (no AVX-512). Inner dot product vectorized 4-wide, scalar remainder.

    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    vmovapd %xmm0, %xmm14        # alpha
    vmovapd %xmm1, %xmm15        # beta

    movq    %rsi, %r14           # r14 = m
    movq    %rdi, %r13           # r13 = n
    movq    %rcx, %r15           # r15 = A base
    movq    %rdx, %r12           # r12 = C base

    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %rbp           # rbp = 8*m  (A row stride in bytes)
    movq    %rdi, %rax
    shlq    $3, %rax
    movq    %rax, %r10           # r10 = 8*n  (C row stride in bytes)

    xorl    %edi, %edi           # i = 0
.Liloop:
    cmpq    %r13, %rdi
    jge     .Ldone

    # r11 = &A[i][0]
    movq    %rbp, %r11
    imulq   %rdi, %r11
    addq    %r15, %r11

    # r9 = &C[i][0]
    movq    %r10, %r9
    imulq   %rdi, %r9
    addq    %r12, %r9
    movq    %r9, %rbx            # rbx = &C[i][j], stepped by 8 bytes per j

    xorl    %esi, %esi           # j = 0
.Ljloop:
    # r8 = &A[j][0]
    movq    %rbp, %r8
    imulq   %rsi, %r8
    addq    %r15, %r8

    # ---- dot product: sum_k A[i][k] * A[j][k] ----
    movq    %r11, %rax           # &A[i][k]
    movq    %r8,  %rcx           # &A[j][k]
    movq    %r14, %rdx           # k counter = m
    vxorpd  %ymm4, %ymm4, %ymm4  # vector accumulator
.Lkvec:
    cmpq    $4, %rdx
    jl      .Lkred
    vmovupd (%rax), %ymm0
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $32, %rax
    addq    $32, %rcx
    subq    $4, %rdx
    jmp     .Lkvec

.Lkred:                          # horizontal sum of ymm4 -> xmm5
    vextractf128 $1, %ymm4, %xmm5
    vaddpd   %xmm4, %xmm5, %xmm5     # [s0+s2, s1+s3]
    vpermilpd $1, %xmm5, %xmm6
    vaddsd   %xmm6, %xmm5, %xmm5     # total

.Lktail:                         # scalar remainder (0..3 elements)
    testq   %rdx, %rdx
    je      .Ldot
    vxorpd  %xmm6, %xmm6, %xmm6
.Ltail:
    vmovsd  (%rax), %xmm7
    vmulsd  (%rcx), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    addq    $8, %rax
    addq    $8, %rcx
    subq    $1, %rdx
    jnz     .Ltail
    vaddsd  %xmm6, %xmm5, %xmm5

.Ldot:                           # C[i][j] = beta*C[i][j] + alpha*dot
    vmulsd  %xmm14, %xmm5, %xmm5   # alpha * dot
    vmovsd  (%rbx), %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6   # beta * C[i][j]
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rbx)

    addq    $8, %rbx              # next C element in this row
    addq    $1, %rsi              # j++
    cmpq    %rdi, %rsi
    jle     .Ljloop               # continue while j <= i
.Ljend:
    addq    $1, %rdi              # i++
    jmp     .Liloop

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
