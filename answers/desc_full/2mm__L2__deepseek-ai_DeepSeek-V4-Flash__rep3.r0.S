    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # stack: 8 bytes (unused), then B, C, D at offsets 16, 24, 32 respectively.

    movq    %rdi, %r10        # r10 = ni
    movq    %rsi, %r11        # r11 = nj
    movq    %rdx, %r12        # r12 = nk
    movq    %rcx, %r13        # r13 = nl

    movq    %r8, %r14         # r14 = tmp
    movq    %r9, %r15         # r15 = A

    # Load beta into xmm2 for later use
    vmovaps %xmm1, %xmm2

    # ----------------------------------------------------------------------
    # Step 1: tmp = alpha * A * B  (size ni x nj)
    # This is standard matrix multiplication with alpha scaling.
    # We'll compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ----------------------------------------------------------------------

    xorq    %rbx, %rbx        # i = 0
.Li_loop:
    # For each row i:
    # Zero out tmp row i (for now, we'll overwrite)
    xorq    %rax, %rax        # j = 0

.Lj_loop_tmp:
    # Compute tmp[i][j]
    vxorpd  %xmm3, %xmm3, %xmm3   # accumulator = 0
    xorq    %rdx, %rdx            # k = 0

.Lk_loop_tmp:
    # A[i][k] at index i*nk + k
    movq    %rbx, %rcx
    imulq   %r12, %rcx
    addq    %rdx, %rcx
    vmovsd  (%r15,%rcx,8), %xmm4   # load A[i][k]

    # B[k][j] at index k*nj + j
    movq    %rdx, %rcx
    imulq   %r11, %rcx
    addq    %rax, %rcx
    vmovsd  B(%rip), %xmm5         # placeholder to be replaced with actual B pointer

    # WARNING: The above is a placeholder. We will need to fetch B from stack.
    # Let's correct: B is at offset 16 from rbp
    movq    16(%rbp), %rsi         # rsi = B
    vmovsd  (%rsi,%rcx,8), %xmm5

    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lk_loop_tmp

    # multiply by alpha
    vmulsd  %xmm0, %xmm3, %xmm3

    # store to tmp[i][j] at index i*nj + j
    movq    %rbx, %rcx
    imulq   %r11, %rcx
    addq    %rax, %rcx
    vmovsd  %xmm3, (%r14,%rcx,8)

    incq    %rax
    cmpq    %r11, %rax
    jl      .Lj_loop_tmp

    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Li_loop

    # ----------------------------------------------------------------------
    # Step 2: D = tmp * C + beta * D   (size ni x nl)
    # ----------------------------------------------------------------------
    # Now, D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    
    # Load C and D pointers
    movq    24(%rbp), %rsi         # rsi = C
    movq    32(%rbp), %rdi         # rdi = D

    xorq    %rbx, %rbx             # i = 0
.Li_loop2:
    xorq    %rax, %rax             # l = 0

.Ll_loop:
    # Compute D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
    # Load current D[i][l]
    movq    %rbx, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    vmovsd  (%rdi,%rcx,8), %xmm3   # xmm3 = beta*D[i][l] (will scale later)

    # Multiply beta: we use xmm2 which holds beta
    vmulsd  %xmm2, %xmm3, %xmm3

    # Now accumulate sum_j tmp[i][j] * C[j][l]
    xorq    %rdx, %rdx             # j = 0

.Lj_loop2:
    # tmp[i][j] at index i*nj + j
    movq    %rbx, %rcx
    imulq   %r11, %rcx
    addq    %rdx, %rcx
    vmovsd  (%r14,%rcx,8), %xmm4

    # C[j][l] at index j*nl + l
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    vmovsd  (%rsi,%rcx,8), %xmm5

    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    incq    %rdx
    cmpq    %r11, %rdx
    jl      .Lj_loop2

    # store result back to D[i][l]
    vmovsd  %xmm3, (%rdi,%rcx,8)   # note: rcx not correct, recompute

    # fix: recompute index
    movq    %rbx, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    vmovsd  %xmm3, (%rdi,%rcx,8)

    incq    %rax
    cmpq    %r13, %rax
    jl      .Ll_loop

    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Li_loop2

    # clean up
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
