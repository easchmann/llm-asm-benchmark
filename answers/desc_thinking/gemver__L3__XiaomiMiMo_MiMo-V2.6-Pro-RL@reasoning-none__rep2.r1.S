    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Align stack to 16 bytes and allocate scratch
    # Original rsp at entry = R (8 mod 16 typically)
    # push rbp: rsp = R-8 (0 mod 16)
    # 5 more pushes: rsp = R-48 (8 mod 16)
    # sub 24: rsp = R-72 (0 mod 16) ✓

    subq    $24, %rsp

    # Save stack args (at R+8..R+32)
    movq    40(%rsp), %rax   # w at R+8 = rsp+8+24+8 = 40
    movq    %rax, (%rsp)     # save w
    movq    48(%rsp), %rax   # x at R+16
    movq    %rax, 8(%rsp)    # save x
    movq    56(%rsp), %rax   # y at R+24
    movq    %rax, 16(%rsp)   # save y
    # z at R+32 = rsp+64

    # Save alpha and beta in xmm registers (callee-saved? No, but we use them
    # throughout our own function, so keep them in our own registers/shadow)
    # We'll put alpha in xmm8, beta in xmm9 (not callee-saved but we don't call anything)

    movsd   %xmm0, %xmm8    # alpha
    movsd   %xmm1, %xmm9    # beta

    # Save all pointers
    movq    %rsi, %r13      # A
    movq    %rdi, %r12      # n
    movq    %rdx, %r14      # u1
    movq    %rcx, %r15      # v1
    movq    %r8,  %rbx      # u2

    # v2 on stack from caller: v2 is the 8th param = r9 register!
    # Actually: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, u1=rdx, v1=rcx, u2=r8, v2=r9
    # w, x, y, z are on stack

    movq    %r9, %r10       # v2

    # ============================================================
    # PHASE 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================

    # r10 = v2
    # r15 = v1, rbx = u2, r14 = u1

    # Loop i from 0 to n-1
    xorq    %r11, %r11      # i = 0

.Lphase1_outer:
    cmpq    %r12, %r11
    jge     .Lphase1_done

    # row pointer A + i*n
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %rsi   # A_row

    # broadcast scalars
    vmovsd  (%r14, %r11, 8), %xmm1  # u1[i]
    vxorpd  %xmm2, %xmm2, %xmm2
    vmovsd  (%rbx, %r11, 8), %xmm3  # u2[i]
    vbroadcastsd %xmm1, %ymm8
    vbroadcastsd %xmm3, %ymm9

    xorq    %rdx, %rdx      # j = 0

    cmpq    $4, %r12
    jl      .Lphase1_scalar

.Lphase1_vec:
    cmpq    %r12, %rdx
    jge     .Lphase1_next

    vmovupd (%rsi, %rdx, 8), %ymm10
    vmovupd (%r15, %rdx, 8), %ymm11
    vmovupd (%r10, %rdx, 8), %ymm12
    vmulpd  %ymm8, %ymm11, %ymm11
    vmulpd  %ymm9, %ymm12, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm12
    vaddpd  %ymm10, %ymm12, %ymm10
    vmovupd %ymm10, (%rsi, %rdx, 8)

    addq    $4, %rdx
    jmp     .Lphase1_vec

.Lphase1_scalar:
    cmpq    %r12, %rdx
    jge     .Lphase1_next

    vmovsd  (%rsi, %rdx, 8), %xmm10
    vmovsd  (%r15, %rdx, 8), %xmm11
    vmovsd  (%r10, %rdx, 8), %xmm12
    vmulsd  %xmm1, %xmm11, %xmm11
    vmulsd  %xmm3, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vaddsd  %xmm10, %xmm12, %xmm10
    vmovsd  %xmm10, (%rsi, %rdx, 8)

    incq    %rdx
    jmp     .Lphase1_scalar

.Lphase1_next:
    incq    %r11
    jmp     .Lphase1_outer

.Lphase1_done:

    # ============================================================
    # PHASE 2: x[j] += beta * sum_i A[i,j] * y[i] + z[j]
    # ============================================================

    movq    8(%rsp), %r8       # x
    movq    16(%rsp), %r9      # y
    movq    64(%rsp), %r10     # z (at R+32 = rsp+24+8+32 = rsp+64)
    movq    %r13, %rsi        # A

    # We'll iterate i=0..n-1, j=0..n-1: x[j] += beta*A[i,j]*y[i]
    # Then x[j] += z[j]

    # Load beta as scalar
    movsd   %xmm9, %xmm11      # beta scalar

    # Broadcast beta into ymm for vector ops
    vbroadcastsd %xmm11, %ymm12

    xorq    %rdx, %rdx         # i = 0

    testq   %r12, %r12
    jle     .Lphase2_z

.Lphase2_outer:
    # i-th row of A
    # y[i]
    vmovsd  (%r9, %rdx, 8), %xmm13
    vbroadcastsd %xmm13, %ymm13    # broadcast y[i]

    xorq    %rcx, %rcx          # j = 0

    cmpq    $4, %r12
    jl      .Lphase2_scalar

.Lphase2_vec:
    cmpq    %r12, %rcx
    jge     .Lphase2_next

    vmovupd (%rsi, %rcx, 8), %ymm14
    vmulpd  %ymm13, %ymm14, %ymm14
    vmulpd  %ymm12, %ymm14, %ymm14   # *beta
    vmovupd (%r8, %rcx, 8), %ymm15
    vaddpd  %ymm15, %ymm14, %ymm15
    vmovupd %ymm15, (%r8, %rcx, 8)

    addq    $4, %rcx
    jmp     .Lphase2_vec

.Lphase2_scalar:
    cmpq    %r12, %rcx
    jge     .Lphase2_next

    vmovsd  (%rsi, %rcx, 8), %xmm14
    vmulsd  %xmm13, %xmm14, %xmm14   # *y[i] scalar
    vmulsd  %xmm11, %xmm14, %xmm14   # *beta
    vmovsd  (%r8, %rcx, 8), %xmm15
    vaddsd  %xmm15, %xmm14, %xmm15
    vmovsd  %xmm15, (%r8, %rcx, 8)

    incq    %rcx
    jmp     .Lphase2_scalar

.Lphase2_next:
    addq    %r12, %rsi
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lphase2_outer

.Lphase2_z:
    # x[j] += z[j]
    movq    8(%rsp), %r8
    movq    64(%rsp), %r10
    xorq    %rcx, %rcx

    cmpq    $4, %r12
    jl      .Lphase2_z_scalar

.Lphase2_z_vec:
    cmpq    %r12, %rcx
    jge     .Lphase3_start

    vmovupd (%r8, %rcx, 8), %ymm1
    vmovupd (%r10, %rcx, 8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r8, %rcx, 8)

    addq    $4, %rcx
    jmp     .Lphase2_z_vec

.Lphase2_z_scalar:
    cmpq    %r12, %rcx
    jge     .Lphase3_start

    vmovsd  (%r8, %rcx, 8), %xmm1
    vmovsd  (%r10, %rcx, 8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%r8, %rcx, 8)

    incq    %rcx
    jmp     .Lphase2_z_scalar

.Lphase3_start:
    # ============================================================
    # PHASE 3: w[i] += alpha * sum_j A[i,j] * x[j]
    # ============================================================

    movq    (%rsp), %r8        # w
    movq    8(%rsp), %r9       # x
    movq    %r13, %rsi        # A

    # alpha scalar in xmm8
    movsd   %xmm8, %xmm11

    vbroadcastsd %xmm11, %ymm12

    xorq    %rdx, %rdx         # i = 0

.Lphase3_outer:
    # dot product of row i of A with x
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd  %xmm15, %xmm15, %xmm15  # scalar accumulator

    xorq    %rcx, %rcx
    cmpq    $4, %r12
    jl      .Lphase3_scalar

.Lphase3_vec:
    cmpq    %r12, %rcx
    jge     .Lphase3_reduce

    vmovupd (%rsi, %rcx, 8), %ymm14
    vmovupd (%r9, %rcx, 8), %ymm13
    vmulpd  %ymm14, %ymm13, %ymm14
    vaddpd  %ymm0, %ymm14, %ymm0

    addq    $4, %rcx
    jmp     .Lphase3_vec

.Lphase3_scalar:
    cmpq    %r12, %rcx
    jge     .Lphase3_reduce

    vmovsd  (%rsi, %rcx, 8), %xmm14
    vmovsd  (%r9, %rcx, 8), %xmm13
    vmulsd  %xmm14, %xmm13, %xmm14
    vaddsd  %xmm15, %xmm14, %xmm15

    incq    %rcx
    jmp     .Lphase3_scalar

.Lphase3_reduce:
    # Horizontal sum of ymm0 plus scalar xmm15
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm15, %xmm0, %xmm0

    # w[i] += alpha * sum
    vmulsd  %xmm11, %xmm0, %xmm0
    vmovsd  (%r8, %rdx, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm1
    vmovsd  %xmm1, (%r8, %rdx, 8)

    addq    %r12, %rsi
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lphase3_outer

    vzeroupper

    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
