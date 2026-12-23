    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx

    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m rounded down to multiple of 4

    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r10              # r10 = &A[i*m]
                                    # rdx = &C[i*n]
.Li_loop:
    xorq    %r9, %r9                # j = 0
    movq    %rcx, %r11              # r11 = &A[j*m]
.Lj_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator
    xorq    %rax, %rax              # k = 0
    cmpq    %rbx, %rax
    jae     .Lk_vec_done
.Lk_vec:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lk_vec
.Lk_vec_done:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # low lane = sum
    cmpq    %rsi, %rax
    jae     .Lk_done
.Lk_tail:
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lk_tail
.Lk_done:
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * dot
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm3  # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r9,8)

    incq    %r9
    leaq    (%r11,%rsi,8), %r11     # next row j of A
    cmpq    %r8, %r9
    jbe     .Lj_loop

    incq    %r8
    leaq    (%r10,%rsi,8), %r10     # next row i of A
    leaq    (%rdx,%rdi,8), %rdx     # next row i of C
    cmpq    %rdi, %r8
    jb      .Li_loop

    vzeroupper
    popq    %rbx
    ret
    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
