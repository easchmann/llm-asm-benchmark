    .text
    .globl  syrk
    .p2align 4
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m rounded down to a multiple of 4

    movq    %rdx, %r9               # r9  = &C[i][0] (current row of C)
    xorl    %edx, %edx              # rdx = i = 0
    movq    %rcx, %r8               # r8  = &A[i][0] (row i of A)

.Li_loop:
    movq    %rcx, %r10              # r10 = &A[j][0] (row j of A, restarts at A)
    xorl    %r11d, %r11d            # r11 = j = 0

.Lj_loop:
    # d = sum_k A[i][k] * A[j][k]   (both rows contiguous, length m)
    vxorpd  %ymm2, %ymm2, %ymm2     # 4-lane accumulator
    xorl    %eax, %eax              # rax = k = 0
.Lk_vec:
    cmpq    %rbx, %rax              # vector part: k < (m & -4)
    jge     .Lk_vec_done
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lk_vec
.Lk_vec_done:
    # horizontal reduction of ymm2 into scalar xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Lk_scalar:
    cmpq    %rsi, %rax              # scalar tail: k < m
    jge     .Lk_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lk_scalar
.Lk_done:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3
    vmulsd  %xmm2, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10     # row j of A advances by m doubles
    incq    %r11
    cmpq    %rdx, %r11              # loop while j <= i (lower triangle incl. diagonal)
    jle     .Lj_loop

    leaq    (%r9,%rdi,8), %r9       # row of C advances by n doubles
    leaq    (%r8,%rsi,8), %r8       # row i of A advances by m doubles
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Li_loop

    vzeroupper
    popq    %rbx
    ret
