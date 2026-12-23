# syrk.S — C = beta*C + (alpha*A*A^T) restricted to the lower triangle of C.
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
#
# System V AMD64 ABI
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx  = C
#   %rcx  = A

    .globl  syrk
    .text
    .p2align 4

# Register usage in the main loop nest:
#   %r12 = n                     (callee-saved)
#   %r13 = m                     (callee-saved)
#   %r14 = C base pointer        (callee-saved)
#   %r15 = A base pointer        (callee-saved)
#   %r8  = i (row index)
#   %r9  = j (col index)
#   %r10 = &C[i][0]
#   %r11 = &A[i][0]
#   %rbx = &A[j][0]   (recomputed each j)
#   %xmm6 = alpha
#   %xmm7 = beta

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movsd   %xmm0, %xmm6        # alpha
    movsd   %xmm1, %xmm7        # beta

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r14          # C
    movq    %rcx, %r15          # A

    xorq    %r8, %r8            # i = 0

.L_i_loop:
    cmpq    %r12, %r8
    jge     .L_i_done

    # %r10 = C + i * (n*8)
    movq    %r12, %rax
    shlq    $3, %rax
    imulq   %r8, %rax
    addq    %r14, %rax
    movq    %rax, %r10

    # %r11 = A + i * (m*8)
    movq    %r13, %rax
    shlq    $3, %rax
    imulq   %r8, %rax
    addq    %r15, %rax
    movq    %rax, %r11

    xorq    %r9, %r9            # j = 0

.L_j_loop:
    cmpq    %r8, %r9
    jg      .L_j_done

    # %rbx = A + j * (m*8)   = &A[j][0]
    movq    %r13, %rax
    shlq    $3, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    movq    %rax, %rbx

    # ---------- dot = sum_{k=0}^{m-1} A[i][k]*A[j][k] ----------
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2     # tail accumulator (lane 0)

    movq    %r13, %rcx              # rcx = remaining k count
    xorq    %rdx, %rdx              # rdx = k (element index)

.L_dot8:
    cmpq    $8, %rcx
    jl      .L_dot4

    vmovupd 0(%r11,%rdx,8), %ymm3
    vmovupd 0(%rbx,%rdx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd 32(%r11,%rdx,8), %ymm3
    vmovupd 32(%rbx,%rdx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $8, %rdx
    subq    $8, %rcx
    jmp     .L_dot8

.L_dot4:
    cmpq    $4, %rcx
    jl      .L_dot_tail

    vmovupd 0(%r11,%rdx,8), %ymm3
    vmovupd 0(%rbx,%rdx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $4, %rdx
    subq    $4, %rcx

.L_dot_tail:
    testq   %rcx, %rcx
    jz      .L_dot_reduce

.L_dot_tail_loop:
    vmovsd  0(%r11,%rdx,8), %xmm3
    vmovsd  0(%rbx,%rdx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rdx
    decq    %rcx
    jnz     .L_dot_tail_loop

.L_dot_reduce:
    # Fold ymm0 -> scalar in xmm3
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    # Fold ymm1 -> scalar in xmm3
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    # Fold ymm2 -> scalar in xmm3 (all tail contributions are in lane 0)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    # Combine: xmm0 = sum(ymm0) + sum(ymm1) + sum(ymm2)
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0      # xmm0 = dot product

    # ---------- C[i][j] = beta * C[i][j] + alpha * dot ----------
    vmovsd  0(%r10,%r9,8), %xmm3      # C[i][j]
    vmulsd  %xmm7, %xmm3, %xmm3       # beta * C[i][j]
    vmulsd  %xmm6, %xmm0, %xmm0       # alpha * dot
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r10,%r9,8)      # store

    incq    %r9
    jmp     .L_j_loop

.L_j_done:
    incq    %r8
    jmp     .L_i_loop

.L_i_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
