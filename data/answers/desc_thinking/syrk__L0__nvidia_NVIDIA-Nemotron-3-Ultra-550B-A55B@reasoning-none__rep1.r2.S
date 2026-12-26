.section .text
.global syrk
.type syrk, @function
.align 16

syrk:
    # Arguments (System V AMD64 ABI):
    # RDI = n
    # RSI = m
    # XMM0 = alpha
    # XMM1 = beta
    # RDX = C (n x n, row-major)
    # RCX = A (n x m, row-major)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved / permanent registers
    movq    %rdi, %r8          # r8  = n
    movq    %rsi, %r15         # r15 = m
    movq    %rdx, %r9          # r9  = C
    movq    %rcx, %r10         # r10 = A

    # Broadcast alpha and beta to YMM registers (4 doubles each)
    vmovq   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2  # ymm2 = alpha
    vmovq   %xmm1, %xmm3
    vbroadcastsd %xmm3, %ymm3  # ymm3 = beta

    # Precompute row strides in bytes: n*8 and m*8
    movq    %r8, %rax
    shlq    $3, %rax           # rax = n * 8
    movq    %rax, %r11         # r11 = C_row_stride (n*8)

    movq    %r15, %rax
    shlq    $3, %rax           # rax = m * 8
    movq    %rax, %r12         # r12 = A_row_stride (m*8)

    xorq    %rbx, %rbx         # rbx = i = 0

.loop_i:
    cmpq    %r8, %rbx
    jge     .end_i

    # Compute base pointers for current row i
    # C_row_i = C + i * n * 8
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r9,%rax), %r14   # r14 = &C[i][0]

    # A_row_i = A + i * m * 8
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r10,%rax), %r13  # r13 = &A[i][0]

    # --- Scale lower triangle of C row i by beta (j = 0 .. i) ---
    # Vectorized by 4
    xorq    %rax, %rax         # rax = j = 0
.scale_loop_vec:
    leaq    4(%rax), %rcx
    cmpq    %rbx, %rcx
    jg      .scale_loop_scalar

    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .scale_loop_vec

.scale_loop_scalar:
    cmpq    %rbx, %rax
    jg      .scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .scale_loop_scalar

.scale_done:

    # --- Accumulate rank-1 updates for k = 0 .. m-1 ---
    xorq    %rsi, %rsi         # rsi = k = 0

.loop_k:
    cmpq    %r15, %rsi
    jge     .end_k

    # Load A[i][k], broadcast, multiply by alpha -> ymm4
    vmovsd  (%r13,%rsi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4   # ymm4 = alpha * A[i][k]

    # Base address of column k in A: &A[0][k]
    leaq    (%r10,%rsi,8), %rdx   # rdx = A_col_k_base

    # Pointer to A[j][k] for current j, starts at j=0
    movq    %rdx, %rdi            # rdi = ptr_A_jk = &A[0][k]

    xorq    %rax, %rax            # rax = j = 0

.loop_j_vec:
    leaq    4(%rax), %rcx
    cmpq    %rbx, %rcx
    jg      .loop_j_scalar

    # Load C[i][j..j+3]
    vmovupd (%r14,%rax,8), %ymm5

    # Load A[j][k], A[j+1][k], A[j+2][k], A[j+3][k] from strided memory
    # Addresses: rdi + 0*r12, rdi + 1*r12, rdi + 2*r12, rdi + 3*r12
    vmovsd  (%rdi), %xmm6
    vmovsd  (%rdi,%r12,1), %xmm7
    vmovsd  (%rdi,%r12,2), %xmm8
    leaq    (%rdi,%r12,4), %rcx   # rcx = rdi + 3*r12
    vmovsd  (%rcx), %xmm9

    # Pack into ymm6: [j, j+1, j+2, j+3]
    vunpcklpd %xmm7, %xmm6, %xmm6     # xmm6 = [j, j+1]
    vunpcklpd %xmm9, %xmm8, %xmm8     # xmm8 = [j+2, j+3]
    vinsertf128 $1, %xmm8, %ymm6, %ymm6

    # Multiply by alpha*A[i][k] and accumulate
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)

    # Advance j by 4, ptr_A_jk by 4 * A_row_stride
    addq    $4, %rax
    leaq    (%rdi,%r12,4), %rdi   # rdi += 4 * r12
    jmp     .loop_j_vec

.loop_j_scalar:
    cmpq    %rbx, %rax
    jg      .end_j

    # Scalar remainder loop
    vmovsd  (%r14,%rax,8), %xmm5
    vmovsd  (%rdi), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6   # xmm4 holds alpha*A[i][k] (low 64 bits of ymm4)
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)

    incq    %rax
    addq    %r12, %rdi
    jmp     .loop_j_scalar

.end_j:
    incq    %rsi
    jmp     .loop_k

.end_k:
    incq    %rbx
    jmp     .loop_i

.end_i:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk

