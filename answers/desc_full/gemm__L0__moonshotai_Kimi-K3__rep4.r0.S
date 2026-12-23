    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 arguments:
#   rdi = ni,  rsi = nj,  rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C,  r8 = A,  r9 = B
#
# Register use inside:
#   rbx = &C[i*nj]        rbp = &A[i*nk]        r12 = &B[k*nj]
#   r13 = j               r14 = nj*8            r15 = nk*8
#   r10 = i               r11 = k               rax = nj & -4
#   ymm4/xmm4 = alpha (all lanes), ymm5/xmm5 = beta (all lanes)
#
# The reference expression  alpha * A[i,k] * B[k,j]  is left-associative,
# i.e. (alpha * A[i,k]) * B[k,j].  We round alpha*A[i,k] once per (i,k),
# then use separate multiply and add (no FMA), so every element of C gets
# exactly the same IEEE roundings as the scalar reference code.

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm4          # alpha in every lane (xmm4 low lane too)
    vbroadcastsd %xmm1, %ymm5          # beta  in every lane (xmm5 low lane too)

    movq    %rsi, %r14
    shlq    $3, %r14                   # r14 = nj * 8  (C/B row stride, bytes)
    movq    %rdx, %r15
    shlq    $3, %r15                   # r15 = nk * 8  (A row stride, bytes)
    movq    %rsi, %rax
    andq    $-4, %rax                  # rax = nj rounded down to multiple of 4

    xorq    %r10, %r10                 # i = 0
    movq    %rcx, %rbx                 # rbx = &C[0*nj]
    movq    %r8,  %rbp                 # rbp = &A[0*nk]

.Li_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    /* for (j = 0..nj-1) C[i][j] *= beta; */
    xorq    %r13, %r13                 # j = 0
.Lscale_vec:
    cmpq    %rax, %r13
    jge     .Lscale_tail
    vmovupd (%rbx,%r13,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6        # C[j..j+3] * beta
    vmovupd %ymm6, (%rbx,%r13,8)
    addq    $4, %r13
    jmp     .Lscale_vec
.Lscale_tail:
    cmpq    %rsi, %r13
    jge     .Lk_init
    vmovsd  (%rbx,%r13,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6        # C[j] * beta
    vmovsd  %xmm6, (%rbx,%r13,8)
    addq    $1, %r13
    jmp     .Lscale_tail

.Lk_init:
    xorq    %r11, %r11                 # k = 0
    movq    %r9, %r12                  # r12 = &B[0*nj]
.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lnext_i

    vmulsd  (%rbp,%r11,8), %xmm4, %xmm2   # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm3             # ymm3 = t (all 4 lanes)

    /* for (j = 0..nj-1) C[i][j] += t * B[k][j]; */
    xorq    %r13, %r13                    # j = 0
.Linner_vec:
    cmpq    %rax, %r13
    jge     .Linner_tail
    vmovupd (%rbx,%r13,8), %ymm6          # C[j..j+3]
    vmulpd  (%r12,%r13,8), %ymm3, %ymm7   # t * B[j..j+3]
    vaddpd  %ymm7, %ymm6, %ymm6           # C + t*B
    vmovupd %ymm6, (%rbx,%r13,8)
    addq    $4, %r13
    jmp     .Linner_vec
.Linner_tail:
    cmpq    %rsi, %r13
    jge     .Lnext_k
    vmovsd  (%rbx,%r13,8), %xmm6          # C[j]
    vmulsd  (%r12,%r13,8), %xmm2, %xmm7   # t * B[j]
    vaddsd  %xmm7, %xmm6, %xmm6           # C + t*B
    vmovsd  %xmm6, (%rbx,%r13,8)
    addq    $1, %r13
    jmp     .Linner_tail

.Lnext_k:
    addq    %r14, %r12                 # B row pointer += nj elements
    addq    $1, %r11                   # k++
    jmp     .Lk_loop

.Lnext_i:
    addq    %r14, %rbx                 # C row pointer += nj elements
    addq    %r15, %rbp                 # A row pointer += nk elements
    addq    $1, %r10                   # i++
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
