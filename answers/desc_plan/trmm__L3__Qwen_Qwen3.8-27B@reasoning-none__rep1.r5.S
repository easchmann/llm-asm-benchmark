.text
.globl trmm

# trmm: B = alpha * (A^T * B)
# A is m x m unit lower triangular, B is m x n, row-major
# System V calling convention:
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    # Save arguments to scratch registers (caller-saved)
    mov     r8, rdi            # r8 = m
    mov     r9, rsi            # r9 = n
    mov     r10, rdx           # r10 = A base
    mov     r11, rcx           # r11 = B base

    # Broadcast alpha to ymm0
    vmovddup ymm0, xmm0        # ymm0 = alpha in all 4 lanes

    # Precompute n_aligned = n & ~3 (number of elements in vector part)
    mov     r13, r9
    and     r13, -4             # r13 = n_aligned (multiple of 4)

    # Outer loop: i from 0 to m-1
    xor     rax, rax           # rax = i = 0

.loop_i:
    cmp     rax, r8
    jge     .done

    # Precompute B_i_base = B + i * n * 8
    mov     rbx, rax
    imul    rbx, r9
    shl     rbx, 3
    lea     rbx, [r11 + rbx]   # rbx = &B[i][0]

    # Middle loop: k from i+1 to m-1
    mov     rcx, rax
    inc     rcx                # rcx = k = i + 1

    # Precompute A_base for column i: A + i*8
    mov     rsi, rax
    shl     rsi, 3
    lea     rsi, [r10 + rsi]   # rsi = &A[0][i]

    cmp     rcx, r8
    jge     .alpha_phase

.loop_k:
    cmp     rcx, r8
    jge     .alpha_phase

    # Compute A[k][i] pointer
    # A[k][i] is at A + k*m + i
    # We have rsi = A + i*8, and we need to add k*m*8
    mov     rdx, rcx
    imul    rdx, r8
    shl     rdx, 3
    lea     r12, [rsi + rdx]   # r12 = &A[k][i]

    # Load and broadcast A[k][i]
    vmovddup ymm1, [r12]

    # Compute B_k_base = B + k * n * 8
    mov     r14, rcx
    imul    r14, r9
    shl     r14, 3
    lea     r14, [r11 + r14]   # r14 = &B[k][0]

    # Vector loop over j
    xor     rdx, rdx           # rdx = j = 0 (in elements)

    test    r13, r13
    je      .loop_k_scalar

.loop_j_vec:
    cmp     rdx, r13
    jge     .loop_k_scalar

    lea     r15, [rdx*8]       # r15 = j * 8

    vmovupd ymm2, [rbx + r15]
    vmovupd ymm3, [r14 + r15]
    vmulpd  ymm3, ymm3, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vmovupd [rbx + r15], ymm2

    add     rdx, 4
    cmp     rdx, r13
    jl      .loop_j_vec

.loop_k_scalar:
    mov     rdx, r13
    cmp     rdx, r9
    jge     .next_k

.loop_k_scalar_inner:
    cmp     rdx, r9
    jge     .next_k

    lea     r15, [rdx*8]       # r15 = j * 8

    movsd   xmm2, [rbx + r15]
    movsd   xmm3, [r14 + r15]
    vfmaddsd xmm2, xmm3, [r12]  # xmm2 += xmm3 * A[k][i]
    movsd   [rbx + r15], xmm2

    inc     rdx
    cmp     rdx, r9
    jl      .loop_k_scalar_inner

.next_k:
    inc     rcx
    # Advance rsi (A pointer) by m*8 (one row of A)
    lea     rsi, [rsi + r8*8]
    # Advance r14 (B_k pointer) by n*8 (one row of B)
    lea     r14, [r14 + r9*8]
    jmp     .loop_k

.alpha_phase:
    xor     rdx, rdx

    test    r13, r13
    je      .loop_alpha_scalar

.loop_alpha_vec:
    cmp     rdx, r13
    jge     .loop_alpha_scalar

    lea     r15, [rdx*8]       # r15 = j * 8

    vmovupd ymm2, [rbx + r15]
    vmulpd  ymm2, ymm2, ymm0
    vmovupd [rbx + r15], ymm2

    add     rdx, 4
    cmp     rdx, r13
    jl      .loop_alpha_vec

.loop_alpha_scalar:
    mov     rdx, r13
    cmp     rdx, r9
    jge     .next_i

.loop_alpha_scalar_inner:
    cmp     rdx, r9
    jge     .next_i

    lea     r15, [rdx*8]       # r15 = j * 8

    movsd   xmm1, [rbx + r15]
    vmulpd  xmm1, xmm1, xmm0
    movsd   [rbx + r15], xmm1

    inc     rdx
    cmp     rdx, r9
    jl      .loop_alpha_scalar_inner

.next_i:
    inc     rax
    cmp     rax, r8
    jl      .loop_i

.done:
    ret
