# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64: n -> rdi, m -> rsi, alpha -> xmm0, beta -> xmm1, C -> rdx, A -> rcx
#
# For each i in [0,n), for each j in [0,i]:
#     dot = sum_k A[i*m+k] * A[j*m+k]      (4-wide AVX accumulator + scalar tail)
#     C[i*n+j] = beta*C[i*n+j] + alpha*dot
#
# NOTE: the scalar tail is accumulated in a separate register, NOT in lane 0 of
# the ymm accumulator: a VEX-128 instruction writing an xmm register zeroes the
# upper 128 bits of the corresponding ymm register, which would destroy the
# partial sums in lanes 2 and 3 of the accumulator.

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp               # alpha at -48(%rbp), beta at -56(%rbp)

    vmovsd  %xmm0, -48(%rbp)        # spill alpha
    vmovsd  %xmm1, -56(%rbp)        # spill beta
    movq    %rdi, %r8               # r8  = n
    movq    %rsi, %r9               # r9  = m
    movq    %rdx, %r10              # r10 = C
    movq    %rcx, %r11              # r11 = A
    xorl    %ebx, %ebx              # i = 0

.Li_loop:                           # ---- row loop over i ----
    movq    %rbx, %rax
    imulq   %r8, %rax               # i*n
    leaq    (%r10,%rax,8), %r12     # r12 = &C[i*n]      (row of C)
    movq    %rbx, %rax
    imulq   %r9, %rax               # i*m
    leaq    (%r11,%rax,8), %r13     # r13 = &A[i*m]      (row i of A)
    xorl    %r14d, %r14d            # j = 0

.Lj_loop:                           # ---- column loop, j in [0, i] ----
    movq    %r14, %rax
    imulq   %r9, %rax               # j*m
    leaq    (%r11,%rax,8), %rdx     # rdx = &A[j*m]      (row j of A)
    movq    %r13, %rax              # rax = &A[i*m]
    movq    %r9, %rcx               # rcx = k counter (m elements)

    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator  [s0 s1 s2 s3]
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar-tail accumulator

.Lk_vec:                            # main loop: 4 doubles per iteration
    cmpq    $4, %rcx
    jb      .Lk_tail
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lk_vec

.Lk_tail:                           # leftover 1..3 doubles
    testq   %rcx, %rcx
    je      .Lk_done
.Lk_scalar:
    vmovsd  (%rax), %xmm0           # A[i][k]
    vmulsd  (%rdx), %xmm0, %xmm0    # A[i][k] * A[j][k]
    vaddsd  %xmm0, %xmm3, %xmm3     # accumulate in separate reg
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jne     .Lk_scalar

.Lk_done:                           # horizontal reduction
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = [s2, s3]
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vpermilpd $1, %xmm0, %xmm1      # xmm1 = [s1+s3, s0+s2]
    vaddsd  %xmm1, %xmm0, %xmm0     # lane0 = s0+s1+s2+s3
    vaddsd  %xmm3, %xmm0, %xmm0     # add scalar-tail part

    # C[i*n+j] = beta*C[i*n+j] + alpha*dot
    vmulsd  -48(%rbp), %xmm0, %xmm0 # alpha * dot
    vmovsd  (%r12,%r14,8), %xmm1    # C[i*n+j]
    vmulsd  -56(%rbp), %xmm1, %xmm1 # beta * C[i*n+j]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%r14,8)

    incq    %r14                    # j++
    cmpq    %rbx, %r14              # j vs i
    jle     .Lj_loop                # loop while j <= i

    incq    %rbx                    # i++
    cmpq    %r8, %rbx               # i vs n
    jl      .Li_loop                # loop while i < n

    vzeroupper
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   syrk, .-syrk
