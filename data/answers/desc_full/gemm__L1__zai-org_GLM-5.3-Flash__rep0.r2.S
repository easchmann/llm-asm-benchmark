# gemm - C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1,
#                 C=rcx, A=r8, B=r9
    .text
    .globl gemm
    .p2align 4
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --- set up persistent registers ---
    movq    %r9,  %r15          # r15 = B (base pointer)
    movq    %rcx, %r13          # r13 = C (current row pointer)
    movq    %r8,  %r14          # r14 = A (current row pointer, advanced by k)
    movq    %rsi, %rbp          # rbp = nj (column count)
    movq    %rdx, %r12          # r12 = nk
    leaq    (,%rsi,8), %rsi     # rsi = nj*8 (B row stride in bytes)
    movq    %rdi, %rbx          # rbx = ni (row counter)

    vbroadcastsd %xmm1, %ymm1   # ymm1[0..3] = beta

    .p2align 4
row_loop:                       # ---- for each row i of C ----
    # --- scale row by beta ---
    movq    %r13, %r11          # r11 -> current C row
    movq    %rbp, %rax          # rax = j counter
scale_32:
    cmpq    $32, %rax
    jl      scale_16
    vmulpd  0(%r11),  %ymm1, %ymm8
    vmulpd  32(%r11), %ymm1, %ymm9
    vmulpd  64(%r11), %ymm1, %ymm10
    vmulpd  96(%r11), %ymm1, %ymm11
    vmovupd %ymm8,  0(%r11)
    vmovupd %ymm9,  32(%r11)
    vmovupd %ymm10, 64(%r11)
    vmovupd %ymm11, 96(%r11)
    addq    $256, %r11
    subq    $32, %rax
    jmp     scale_32
scale_16:
    cmpq    $16, %rax
    jl      scale_8
    vmulpd  0(%r11),  %ymm1, %ymm8
    vmulpd  32(%r11), %ymm1, %ymm9
    vmovupd %ymm8,  0(%r11)
    vmovupd %ymm9,  32(%r11)
    addq    $128, %r11
    subq    $16, %rax
scale_8:
    cmpq    $8, %rax
    jl      scale_1
    vmulpd  0(%r11), %ymm1, %ymm8
    vmovupd %ymm8,  0(%r11)
    addq    $64, %r11
    subq    $8, %rax
scale_1:
    testq   %rax, %rax
    jz      k_start
    vmovsd  0(%r11), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vmovsd  %xmm8, 0(%r11)
    addq    $8, %r11
    decq    %rax
    jnz     scale_1

    # --- accumulate alpha * A[i][k] * B[k][j] over k ---
k_start:
    xorl    %eax, %eax          # k = 0
    movq    %r15, %r8           # r8 -> current B row (k = 0)
k_loop:
    vmulsd  (%r14), %xmm0, %xmm3    # xmm3 = alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm2       # ymm2 = ab (broadcast)
    movq    %r13, %r11          # r11 -> C row
    movq    %rbp, %r10          # r10 = j counter
inner_32:
    cmpq    $32, %r10
    jl      inner_16
    vmulpd  0(%r8),   %ymm2, %ymm8
    vaddpd  0(%r11),  %ymm8, %ymm8
    vmovupd %ymm8,  0(%r11)
    vmulpd  32(%r8),  %ymm2, %ymm9
    vaddpd  32(%r11), %ymm9, %ymm9
    vmovupd %ymm9,  32(%r11)
    vmulpd  64(%r8),  %ymm2, %ymm10
    vaddpd  64(%r11), %ymm10, %ymm10
    vmovupd %ymm10, 64(%r11)
    vmulpd  96(%r8),  %ymm2, %ymm11
    vaddpd  96(%r11), %ymm11, %ymm11
    vmovupd %ymm11, 96(%r11)
    addq    $256, %r11
    addq    $256, %r8
    subq    $32, %r10
    jmp     inner_32
inner_16:
    cmpq    $16, %r10
    jl      inner_8
    vmulpd  0(%r8),   %ymm2, %ymm8
    vaddpd  0(%r11),  %ymm8, %ymm8
    vmovupd %ymm8,  0(%r11)
    vmulpd  32(%r8),  %ymm2, %ymm9
    vaddpd  32(%r11), %ymm9, %ymm9
    vmovupd %ymm9,  32(%r11)
    addq    $128, %r11
    addq    $128, %r8
    subq    $16, %r10
inner_8:
    cmpq    $8, %r10
    jl      inner_1
    vmulpd  0(%r8), %ymm2, %ymm8
    vaddpd  0(%r11), %ymm8, %ymm8
    vmovupd %ymm8, 0(%r11)
    addq    $64, %r11
    addq    $64, %r8
    subq    $8, %r10
inner_1:
    testq   %r10, %r10
    jz      k_next
    vmulsd  0(%r8), %xmm2, %xmm8    # xmm8 = ab * B[k][j]
    vaddsd  0(%r11), %xmm8, %xmm8   # += C[i][j]
    vmovsd  %xmm8, 0(%r11)
    addq    $8, %r11
    addq    $8, %r8
    decq    %r10
    jnz     inner_1
k_next:
    addq    %rsi, %r8           # advance to next B row (k+1)
    addq    $8, %r14            # advance to A[i][k+1]
    incq    %rax
    cmpq    %r12, %rax
    jl      k_loop

    # --- advance to next C row ---
    # r14 already points at A[(i+1)*nk] after the k loop advanced it
    # nk times by 8 bytes; no further adjustment is needed.
    leaq    (%r13,%rbp,8), %r13     # C += nj*8
    decq    %rbx
    jnz     row_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
