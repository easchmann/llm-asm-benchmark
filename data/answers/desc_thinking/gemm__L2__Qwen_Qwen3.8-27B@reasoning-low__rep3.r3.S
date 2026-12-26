    .globl gemm
    .type gemm, @function

    .text

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp

    # Store parameters on the stack
    movq    %rdi, -8(%rbp)       # ni
    movq    %rsi, -16(%rbp)      # nj
    movq    %rdx, -24(%rbp)      # nk
    movsd   %xmm0, -32(%rbp)     # alpha
    movsd   %xmm1, -40(%rbp)     # beta
    movq    %rcx, -48(%rbp)      # C
    movq    %r8,  -56(%rbp)      # A
    movq    %r9,  -64(%rbp)      # B

    # i = 0
    xorq    %rcx, %rcx
.Li_loop:
    movq    -8(%rbp), %rax
    cmpq    %rcx, %rax
    jge     .Ldone

    # j = 0
    xorq    %rdx, %rdx
.Lj_loop:
    movq    -16(%rbp), %rax
    cmpq    %rdx, %rax
    jge     .Lnext_i

    # Load nj and nk into caller-saved registers
    movq    -16(%rbp), %r8       # r8 = nj
    movq    -24(%rbp), %r9       # r9 = nk

    # r10 = &A[i * nk]
    movq    %r9, %rax
    imulq   %rcx, %rax
    movq    -56(%rbp), %rsi
    leaq    (%rsi, %rax, 8), %r10

    # r11 = &B[j]
    movq    -64(%rbp), %rsi
    leaq    (%rsi, %rdx, 8), %r11

    # Check if we can process 2 columns with SIMD
    movq    %r8, %rax
    subq    %rdx, %rax
    cmpq    $2, %rax
    jl      .Lscalar_j

    # ===== SIMD 2-wide inner loop =====
    xorpd   %xmm0, %xmm0         # acc = [0, 0]
    xorq    %rax, %rax           # k = 0
.Lk_simd:
    movsd   (%r10), %xmm1        # a = A[i*nk + k]
    unpcklpd %xmm1, %xmm1        # [a, a]
    movupd  (%r11), %xmm2        # [B[k*nj+j], B[k*nj+j+1]]
    mulpd   %xmm2, %xmm1         # [a*b0, a*b1]
    addpd   %xmm1, %xmm0         # acc += [a*b0, a*b1]
    addq    $8, %r10
    leaq    (%r11, %r8, 8), %r11
    incq    %rax
    cmpq    %r9, %rax
    jne     .Lk_simd

    # C[i*nj+j] = alpha*acc[0] + beta*C[i*nj+j]
    # C[i*nj+j+1] = alpha*acc[1] + beta*C[i*nj+j+1]
    movq    %rcx, %rdi
    imulq   %r8, %rdi
    addq    %rdx, %rdi
    movq    -48(%rbp), %rsi
    leaq    (%rsi, %rdi, 8), %rsi

    movupd  (%rsi), %xmm1        # [C[j], C[j+1]]
    movsd   -40(%rbp), %xmm2     # beta
    unpcklpd %xmm2, %xmm2        # [beta, beta]
    mulpd   %xmm2, %xmm1         # [beta*C[j], beta*C[j+1]]
    movsd   -32(%rbp), %xmm2     # alpha
    unpcklpd %xmm2, %xmm2        # [alpha, alpha]
    mulpd   %xmm2, %xmm0         # [alpha*acc0, alpha*acc1]
    addpd   %xmm1, %xmm0
    movupd  %xmm0, (%rsi)

    addq    $2, %rdx
    jmp     .Lj_loop

    # ===== Scalar inner loop (1 column) =====
.Lscalar_j:
    xorpd   %xmm0, %xmm0         # acc = 0
    xorq    %rax, %rax           # k = 0
.Lk_scalar:
    movsd   (%r10), %xmm1
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r10
    leaq    (%r11, %r8, 8), %r11
    incq    %rax
    cmpq    %r9, %rax
    jne     .Lk_scalar

    # C[i*nj+j] = alpha*acc + beta*C[i*nj+j]
    movq    %rcx, %rdi
    imulq   %r8, %rdi
    addq    %rdx, %rdi
    movq    -48(%rbp), %rsi
    leaq    (%rsi, %rdi, 8), %rsi

    movsd   (%rsi), %xmm1
    movsd   -40(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -32(%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi)

    incq    %rdx
    jmp     .Lj_loop

.Lnext_i:
    incq    %rcx
    jmp     .Li_loop

.Ldone:
    leave
    ret

    .size gemm, . - gemm
