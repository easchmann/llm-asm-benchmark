#include <x86intrin.h>

.section .text
.balign 16
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
# RDI = n, XMM0 = alpha, XMM1 = beta
# RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
# Stack: [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z (relative to entry RSP)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp                 # 16-byte align + spill space (alpha, beta, v2, stride_n8)

    # --- Save arguments ---
    movq    %rdi, %rbx                # rbx = n
    movsd   %xmm0, 8(%rsp)            # spill alpha
    movsd   %xmm1, 16(%rsp)           # spill beta
    movq    %rsi, %r12                # r12 = A (base)
    movq    %rdx, %r13                # r13 = u1
    movq    %rcx, %r14                # r14 = v1
    movq    %r8,  %r15                # r15 = u2
    movq    %r9,  24(%rsp)            # spill v2

    # Stack arguments (7th-10th) at rbp+16, rbp+24, rbp+32, rbp+40
    movq    16(%rbp), %rsi            # rsi = w
    movq    24(%rbp), %rdi            # rdi = x
    movq    32(%rbp), %rcx            # rcx = y
    movq    40(%rbp), %r8             # r8  = z
    movq    24(%rsp), %r9             # r9  = v2 (restored)

    testq   %rbx, %rbx
    jle     .L_exit

    # Precompute stride_n8 = n * 8 (bytes per row)
    leaq    (%rbx,%rbx,3), %r10       # r10 = n * 4
    salq    $1, %r10                  # r10 = n * 8 (stride in bytes)
    movq    %r10, 32(%rsp)            # save stride_n8

    # ============================================================
    # Kernel 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Row-wise, vectorized inner loop (AVX2, 4 doubles)
    # ============================================================
    xorq    %rax, %rax                # rax = i = 0
    movq    %r12, %r11                # r11 = row_ptr = A + i*stride_n8

.L_k1_outer:
    # Load u1[i], u2[i] and broadcast to YMM
    vmovsd  (%r13,%rax,8), %xmm10     # u1[i]
    vmovsd  (%r15,%rax,8), %xmm11     # u2[i]
    vbroadcastsd %xmm10, %ymm10       # ymm10 = [u1[i], u1[i], u1[i], u1[i]]
    vbroadcastsd %xmm11, %ymm11       # ymm11 = [u2[i], u2[i], u2[i], u2[i]]

    xorq    %rdx, %rdx                # rdx = j = 0
.L_k1_inner:
    # Load v1[j..j+3], v2[j..j+3]
    vmovupd (%r14,%rdx,8), %ymm0      # v1
    vmovupd (%r9,%rdx,8),  %ymm1      # v2

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm0, %ymm10, %ymm2
    vmulpd  %ymm1, %ymm11, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    # Load A[i,j..j+3], add, store
    vmovupd (%r11,%rdx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdx,8)

    addq    $4, %rdx
    cmpq    %rbx, %rdx
    jl      .L_k1_inner

    # Next row
    addq    %r10, %r11                # row_ptr += stride_n8
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_k1_outer

    # ============================================================
    # Kernel 2: x[i] += beta * sum_j A[j,i] * y[j]  (x += beta * A^T * y)
    # Optimized as: for j in 0..n-1: load y[j], broadcast, load A[j,:] (row), mul-add to x[:]
    # This accesses A row-wise (good) and x sequentially (good).
    # ============================================================
    vmovsd  16(%rsp), %xmm9           # xmm9 = beta
    vbroadcastsd %xmm9, %ymm9         # ymm9 = beta

    movq    %r12, %r11                # r11 = row_ptr = A
    xorq    %rax, %rax                # rax = j = 0

.L_k2_outer:
    vmovsd  (%rcx,%rax,8), %xmm0      # y[j]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = y[j]

    xorq    %rdx, %rdx                # rdx = i = 0
.L_k2_inner:
    vmovupd (%rdi,%rdx,8), %ymm1      # x[i..i+3]
    vmovupd (%r11,%rdx,8), %ymm2      # A[j,i..i+3]

    vmulpd  %ymm2, %ymm0, %ymm2       # A * y[j]
    vmulpd  %ymm2, %ymm9, %ymm2       # * beta
    vaddpd  %ymm2, %ymm1, %ymm1       # x += ...
    vmovupd %ymm1, (%rdi,%rdx,8)      # store x

    addq    $4, %rdx
    cmpq    %rbx, %rdx
    jl      .L_k2_inner

    addq    %r10, %r11                # next row of A
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_k2_outer

    # ============================================================
    # Kernel 3: x[i] += z[i]
    # ============================================================
    xorq    %rdx, %rdx
.L_k3_loop:
    vmovupd (%rdi,%rdx,8), %ymm0      # x
    vmovupd (%r8,%rdx,8),  %ymm1      # z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rdx,8)
    addq    $4, %rdx
    cmpq    %rbx, %rdx
    jl      .L_k3_loop

    # ============================================================
    # Kernel 4: w[i] += alpha * sum_j A[i,j] * x[j]  (w += alpha * A * x)
    # Standard row-wise GEMV: for each row i, dot(A[i,:], x) * alpha + w[i]
    # ============================================================
    vmovsd  8(%rsp), %xmm9            # xmm9 = alpha
    vbroadcastsd %xmm9, %ymm9         # ymm9 = alpha

    movq    %r12, %r11                # r11 = row_ptr = A
    xorq    %rax, %rax                # rax = i = 0

.L_k4_outer:
    vxorpd  %ymm10, %ymm10, %ymm10    # ymm10 = accumulator (sum_j A[i,j]*x[j])
    xorq    %rdx, %rdx                # rdx = j = 0
.L_k4_inner:
    vmovupd (%r11,%rdx,8), %ymm0      # A[i,j..j+3]
    vmovupd (%rdi,%rdx,8), %ymm1      # x[j..j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm10  # acc += A * x
    addq    $4, %rdx
    cmpq    %rbx, %rdx
    jl      .L_k4_inner

    # Horizontal sum of ymm10 (4 doubles)
    vperm2f128 $1, %ymm10, %ymm10, %ymm11  # swap 128-bit lanes
    vaddpd  %ymm11, %ymm10, %ymm10
    vhaddpd %ymm10, %ymm10, %ymm10
    vperm2f128 $1, %ymm10, %ymm10, %ymm11  # sum high/low 128
    vaddsd  %xmm11, %xmm10, %xmm10

    # Scale by alpha
    vmulsd  %xmm9, %xmm10, %xmm10

    # Load w[i], add, store
    vmovsd  (%rsi,%rax,8), %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11
    vmovsd  %xmm11, (%rsi,%rax,8)

    addq    %r10, %r11                # next row
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_k4_outer

.L_exit:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
