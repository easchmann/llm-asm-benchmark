.text
.globl trmm

# trmm: B = alpha * (A^T * B)
# A is m x m unit lower triangular, B is m x n, row-major
# System V calling convention:
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    # Save arguments to scratch registers
    movq    r8, rdi            # r8 = m
    movq    r9, rsi            # r9 = n
    movq    r10, rdx           # r10 = A base
    movq    r11, rcx           # r11 = B base

    # Broadcast alpha to ymm0
    vmovddup ymm0, xmm0        # ymm0 = alpha in all 4 lanes

    # Precompute n_aligned = n & ~3 (number of elements in vector part)
    movq    r13, r9
    andq    r13, $-4           # r13 = n_aligned (multiple of 4)

    # Outer loop: i from 0 to m-1
    xorq    rax, rax           # rax = i = 0

.loop_i:
    cmpq    rax, r8
    jge     .done

    # Precompute B_i_base = B + i * n * 8
    movq    rbx, rax
    imulq   rbx, r9
    shlq    rbx, $3
    leaq    rbx, [r11 + rbx]   # rbx = &B[i][0]

    # Middle loop: k from i+1 to m-1
    movq    rcx, rax
    incq    rcx                # rcx = k = i + 1

    # Precompute A_base for column i: A + i*8
    movq    rsi, rax
    shlq    rsi, $3
    leaq    rsi, [r10 + rsi]   # rsi = &A[0][i]

    cmpq    rcx, r8
    jge     .alpha_phase

.loop_k:
    cmpq    rcx, r8
    jge     .alpha_phase

    # Compute A[k][i] pointer
    movq    rdx, rcx
    imulq   rdx, r8
    shlq    rdx, $3
    leaq    r12, [rsi + rdx]   # r12 = &A[k][i]

    # Load and broadcast A[k][i]
    vmovddup ymm1, [r12]

    # Compute B_k_base = B + k * n * 8
    movq    r14, rcx
    imulq   r14, r9
    shlq    r14, $3
    leaq    r14, [r11 + r14]   # r14 = &B[k][0]

    # Vector loop over j
    xorq    rdx, rdx           # rdx = j = 0 (in elements)

    testq   r13, r13
    je      .loop_k_scalar

.loop_j_vec:
    cmpq    rdx, r13
    jge     .loop_k_scalar

    leaq    r15, [rdx*8]       # r15 = j * 8

    vmovupd ymm2, [rbx + r15]
    vmovupd ymm3, [r14 + r15]
    vmulpd  ymm3, ymm3, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vmovupd [rbx + r15], ymm2

    addq    rdx, $4
    cmpq    rdx, r13
    jl      .loop_j_vec

.loop_k_scalar:
    movq    rdx, r13
    cmpq    rdx, r9
    jge     .next_k

.loop_k_scalar_inner:
    cmpq    rdx, r9
    jge     .next_k

    leaq    r15, [rdx*8]       # r15 = j * 8

    movsd   xmm2, [rbx + r15]
    movsd   xmm3, [r14 + r15]
    vmulpd  xmm3, xmm3, ymm1
    vaddpd  xmm2, xmm2, xmm3
    movsd   [rbx + r15], xmm2

    incq    rdx
    cmpq    rdx, r9
    jl      .loop_k_scalar_inner

.next_k:
    incq    rcx
    leaq    rsi, [rsi + r8*8]
    leaq    r14, [r14 + r9*8]
    jmp     .loop_k

.alpha_phase:
    xorq    rdx, rdx

    testq   r13, r13
    je      .loop_alpha_scalar

.loop_alpha_vec:
    cmpq    rdx, r13
    jge     .loop_alpha_scalar

    leaq    r15, [rdx*8]       # r15 = j * 8

    vmovupd ymm2, [rbx + r15]
    vmulpd  ymm2, ymm2, ymm0
    vmovupd [rbx + r15], ymm2

    addq    rdx, $4
    cmpq    rdx, r13
    jl      .loop_alpha_vec

.loop_alpha_scalar:
    movq    rdx, r13
    cmpq    rdx, r9
    jge     .next_i

.loop_alpha_scalar_inner:
    cmpq    rdx, r9
    jge     .next_i

    leaq    r15, [rdx*8]       # r15 = j * 8

    movsd   xmm1, [rbx + r15]
    vmulpd  xmm1, xmm1, xmm0
    movsd   [rbx + r15], xmm1

    incq    rdx
    cmpq    rdx, r9
    jl      .loop_alpha_scalar_inner

.next_i:
    incq    rax
    cmpq    rax, r8
    jl      .loop_i

.done:
    ret
