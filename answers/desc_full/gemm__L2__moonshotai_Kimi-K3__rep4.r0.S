# gemm: C = alpha * A * B + beta * C
#   void gemm(long ni, long nj, long nk, double alpha, double beta,
#             double *C, const double *A, const double *B)
#
# System V AMD64 argument registers:
#   %rdi = ni, %rsi = nj, %rdx = nk
#   %xmm0 = alpha, %xmm1 = beta
#   %rcx = C, %r8 = A, %r9 = B
#
# Strategy: for each row i of C, process j in blocks of 16 (4 ymm
# accumulators), then blocks of 4 (1 ymm), then scalar remainder.
# For each j-block, the whole k-loop accumulates alpha*A*B in registers,
# then beta*C is added and the result stored back.

    .text
    .globl  gemm
    .type   gemm, @function
    .p2align 4
gemm:
    pushq   %rbx
    pushq   %r14

    vbroadcastsd %xmm0, %ymm8        # ymm8 = alpha in all lanes
    vbroadcastsd %xmm1, %ymm9        # ymm9 = beta  in all lanes
    movq    %rsi, %r14
    shlq    $3, %r14                 # r14 = nj*8 = row stride of B and C

# --- outer loop over rows i of A and C ---
# r8  = pointer to current row of A (A + i*nk)
# rcx = pointer to current row of C (C + i*nj)
    .p2align 4
Lrow:
    xorq    %r10, %r10               # j = 0

# --- blocks of 16 columns ---
Lj16:
    leaq    16(%r10), %rax
    cmpq    %rsi, %rax               # j+16 > nj ?
    jg      Lj4
    vxorpd  %ymm0, %ymm0, %ymm0      # accumulators for C[i][j+0..15]
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %r8, %rbx                # rbx  = &A[i][k]
    leaq    (%r9,%r10,8), %r11       # r11  = &B[k][j]
    movq    %rdx, %rax               # rax  = k counter = nk
    .p2align 4
Lk16:
    vbroadcastsd (%rbx), %ymm5       # a = A[i][k]
    vmovupd (%r11), %ymm4
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r11), %ymm4
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd 64(%r11), %ymm4
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 96(%r11), %ymm4
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $8, %rbx                 # next A[i][k]
    addq    %r14, %r11               # next row of B
    decq    %rax
    jne     Lk16

    leaq    (%rcx,%r10,8), %r11      # r11 = &C[i][j]
    vmulpd  %ymm8, %ymm0, %ymm0      # alpha*sum
    vmovupd (%r11), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4      # beta*C
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    vmulpd  %ymm8, %ymm1, %ymm1
    vmovupd 32(%r11), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, 32(%r11)
    vmulpd  %ymm8, %ymm2, %ymm2
    vmovupd 64(%r11), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, 64(%r11)
    vmulpd  %ymm8, %ymm3, %ymm3
    vmovupd 96(%r11), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, 96(%r11)

    addq    $16, %r10
    jmp     Lj16

# --- blocks of 4 columns ---
Lj4:
    leaq    4(%r10), %rax
    cmpq    %rsi, %rax               # j+4 > nj ?
    jg      Ljs
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8, %rbx
    leaq    (%r9,%r10,8), %r11
    movq    %rdx, %rax
    .p2align 4
Lk4:
    vbroadcastsd (%rbx), %ymm5
    vmovupd (%r11), %ymm4
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $8, %rbx
    addq    %r14, %r11
    decq    %rax
    jne     Lk4

    leaq    (%rcx,%r10,8), %r11
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd (%r11), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $4, %r10
    jmp     Lj4

# --- scalar remainder columns ---
Ljs:
    cmpq    %rsi, %r10               # j >= nj ?
    jge     Lrowdone
    vxorpd  %xmm0, %xmm0, %xmm0      # sum = 0
    movq    %r8, %rbx
    leaq    (%r9,%r10,8), %r11
    movq    %rdx, %rax
    .p2align 4
Lks:
    vmovsd  (%rbx), %xmm5            # A[i][k]
    vmulsd  (%r11), %xmm5, %xmm5     # * B[k][j]
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $8, %rbx
    addq    %r14, %r11
    decq    %rax
    jne     Lks

    leaq    (%rcx,%r10,8), %r11
    vmulsd  %xmm8, %xmm0, %xmm0      # alpha*sum
    vmovsd  (%r11), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4      # beta*C[i][j]
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    incq    %r10
    jmp     Ljs

# --- advance to next row ---
Lrowdone:
    leaq    (%r8,%rdx,8), %r8        # A += nk
    addq    %r14, %rcx               # C += nj
    decq    %rdi                     # rows remaining
    jne     Lrow

    vzeroupper
    popq    %r14
    popq    %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
