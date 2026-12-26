# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# C is n x n, row-major, stride n.
# A is n x m, row-major, stride m.
#
# For each i in [0, n), for each j in [0, i] (lower triangle incl diag):
#   dot = sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
#   C[i*n+j] = alpha*dot + beta*C[i*n+j]

.globl syrk
.text
.p2align 4
syrk:
    # Save callee-saved registers we use
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    # Broadcast alpha, beta into xmm regs we keep alive
    vmovsd  %xmm0, %xmm0, %xmm0      # alpha in xmm0 low
    vmovsd  %xmm1, %xmm1, %xmm1      # beta in xmm1 low
    vmovddup %xmm0, %xmm8            # xmm8 = alpha,alpha (for scalar use low only)
    vmovddup %xmm1, %xmm9            # xmm9 = beta,beta

    movq    %rdi, %r8                # n
    movq    %rsi, %r9                # m
    movq    %rdx, %r10               # C
    movq    %rcx, %r11               # A

    xorq    %r12, %r12               # i = 0

.Li_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # rowA_i = A + i*m*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %r13    # r13 = &A[i*m]

    xorq    %r14, %r14               # j = 0

.Lj_loop:
    cmpq    %r12, %r14
    jg      .Lj_done                 # j <= i

    # rowA_j = A + j*m*8
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %r15    # r15 = &A[j*m]

    # dot product over k = 0..m-1 of A[i*m+k]*A[j*m+k]
    xorq    %rbx, %rbx               # k = 0
    vxorpd  %ymm2, %ymm2, %ymm2      # accumulator (4 doubles)

    movq    %r9, %rbp
    andq    $-4, %rbp                # m rounded down to multiple of 4

.Lk_loop_vec:
    cmpq    %rbp, %rbx
    jge     .Lk_loop_vec_done
    vmovupd (%r13, %rbx, 8), %ymm3
    vmovupd (%r15, %rbx, 8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rbx
    jmp     .Lk_loop_vec

.Lk_loop_vec_done:
    # horizontal sum of ymm2 into xmm5 (scalar)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2       # xmm2 = sum of 2 halves (2 doubles)
    vhaddpd %xmm2, %xmm2, %xmm5       # xmm5[0] = sum of both

.Lk_loop_scalar:
    cmpq    %r9, %rbx
    jge     .Lk_loop_done
    vmovsd  (%r13, %rbx, 8), %xmm6
    vmovsd  (%r15, %rbx, 8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rbx
    jmp     .Lk_loop_scalar

.Lk_loop_done:
    # dot = xmm5 (scalar double)
    # compute C[i*n+j] address
    movq    %r12, %rax
    imulq   %r8, %rax
    addq    %r14, %rax
    leaq    (%r10, %rax, 8), %rax    # &C[i*n+j]

    vmulsd  %xmm8, %xmm5, %xmm5      # alpha * dot
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6      # beta * C[i,j]
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rax)

    incq    %r14
    jmp     .Lj_loop

.Lj_done:
    incq    %r12
    jmp     .Li_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
