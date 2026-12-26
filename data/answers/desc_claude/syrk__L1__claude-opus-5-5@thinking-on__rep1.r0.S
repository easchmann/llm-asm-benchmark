# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
# For j <= i: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    leaq    0(,%rsi,8), %r12        # r12 = m*8 (row stride of A, bytes)
    movq    %rsi, %r13
    andq    $-4, %r13               # r13 = m & ~3

    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r9               # r9 = &A[i][0]
    movq    %rdx, %r10              # r10 = &C[i][0]

.Li_loop:
    xorq    %r11, %r11              # j = 0
    movq    %rcx, %rax              # rax = &A[j][0]

.Lj_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator
    xorq    %rbx, %rbx              # k = 0

    cmpq    %r13, %rbx
    jae     .Lk_vec_done
.Lk_vec:
    vmovupd (%r9,%rbx,8), %ymm3
    vmulpd  (%rax,%rbx,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rbx
    cmpq    %r13, %rbx
    jb      .Lk_vec
.Lk_vec_done:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # low lane = vector sum

    cmpq    %rsi, %rbx
    jae     .Lk_tail_done
.Lk_tail:
    vmovsd  (%r9,%rbx,8), %xmm3
    vmulsd  (%rax,%rbx,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rbx
    cmpq    %rsi, %rbx
    jb      .Lk_tail
.Lk_tail_done:
    vmulsd  %xmm0, %xmm2, %xmm2             # alpha * sum
    vmulsd  (%r10,%r11,8), %xmm1, %xmm3     # beta * C[i][j]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r11,8)

    addq    %r12, %rax              # next row j of A
    incq    %r11
    cmpq    %r8, %r11
    jbe     .Lj_loop                # while j <= i

    addq    %r12, %r9               # next row i of A
    leaq    (%r10,%rdi,8), %r10     # next row i of C
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Li_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
