.text
.globl trmm

# trmm: B = alpha * (A^T * B)
# A is m x m unit lower triangular, B is m x n, row-major
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    # Use caller-saved registers only to avoid prologue/epilogue
    # r8 = m, r9 = n, r10 = A, r11 = B
    mov     r8, rdi        # r8 = m
    mov     r9, rsi        # r9 = n
    mov     r10, rdx       # r10 = A base
    mov     r11, rcx       # r11 = B base

    # Broadcast alpha to ymm0
    vmovddup ymm0, xmm0    # ymm0 = alpha in all 4 lanes

    # Outer loop: i from 0 to m-1
    xor     rax, rax       # rax = i = 0

    # Check if m is zero (though problem says m >= 1)
    test    r8, r8
    jle     .done

.loop_i:
    # rax = i
    cmp     rax, r8
    jge     .done

    # Precompute B_i_base = B + i * n (byte offset)
    mov     rbx, rax
    imul    rbx, r9        # rbx = i * n
    shl     rbx, 3         # rbx = i * n * 8
    lea     rbx, [r11 + rbx]  # rbx = &B[i][0]

    # Middle loop: k from i+1 to m-1
    mov     rcx, rax
    inc     rcx            # rcx = k = i + 1

    # If i == m-1, k starts at m, so loop is empty
    # Check if k < m
    cmp     rcx, r8
    jge     .alpha_phase

    # Precompute A_base_for_col_i = A + i * 8 (byte offset)
    # A[k][i] is at A + k*m + i, so we need to add k*m*8 for each k
    mov     rsi, rax
    shl     rsi, 3         # rsi = i * 8
    lea     rsi, [r10 + rsi]  # rsi = &A[0][i]

    # Precompute n_aligned = n & ~3
    mov     r13, r9
    and     r13, -4        # r13 = n_aligned (multiple of 4)

.loop_k:
    cmp     rcx, r8
    jge     .alpha_phase   # if k >= m, exit to alpha phase

    # Compute A[k][i] pointer: rsi + k*m*8
    # But rsi already has i*8, so we need rsi + k*m*8
    # Let's compute: A + (k*m + i) * 8 = A + k*m*8 + i*8
    # We have rsi = A + i*8, so we need to add k*m*8
    mov     rdx, rcx
    imul    rdx, r8        # rdx = k * m
    shl     rdx, 3         # rdx = k * m * 8
    lea     r12, [rsi + rdx]  # r12 = &A[k][i]

    # Load and broadcast A[k][i]
    vmovddup ymm1, qword [r12]

    # Compute B_k_base = B + k * n
    mov     r14, rcx
    imul    r14, r9        # r14 = k * n
    shl     r14, 3         # r14 = k * n * 8
    lea     r14, [r11 + r14]  # r14 = &B[k][0]

    # Vector loop over j: j from 0 to n_aligned - 1, step 4
    xor     rdx, rdx       # rdx = j = 0 (in elements)

    test    r13, r13
    je      .loop_k_scalar # if n_aligned == 0, skip to scalar

.loop_j_vec:
    cmp     rdx, r13
    jge     .loop_k_scalar # if j >= n_aligned, go to scalar

    # rdx is in elements, convert to bytes
    mov     r15, rdx
    shl     r15, 3         # r15 = j * 8

    vmovupd ymm2, [rbx + r15]   # ymm2 = B[i][j..j+3]
    vmovupd ymm3, [r14 + r15]   # ymm3 = B[k][j..j+3]
    vmulpd  ymm3, ymm3, ymm1    # ymm3 = B[k][j..j+3] * A[k][i]
    vaddpd  ymm2, ymm2, ymm3    # ymm2 += ymm3
    vmovupd [rbx + r15], ymm2   # store back to B[i][j..j+3]

    add     rdx, 4         # j += 4
    cmp     rdx, r13
    jl      .loop_j_vec

.loop_k_scalar:
    # Scalar loop over j: j from n_aligned to n-1
    mov     rdx, r13       # rdx = n_aligned
    cmp     rdx, r9
    jge     .next_k        # if n_aligned >= n, no scalar elements

.loop_k_scalar_inner:
    cmp     rdx, r9
    jge     .next_k        # if j >= n, done

    mov     r15, rdx
    shl     r15, 3         # r15 = j * 8

    movsd   xmm2, [rbx + r15]   # xmm2 = B[i][j]
    movsd   xmm3, [r14 + r15]   # xmm3 = B[k][j]
    vmulpd  xmm3, xmm3, ymm1    # xmm3 = B[k][j] * A[k][i] (lower 64 bits of ymm1)
    vaddpd  xmm2, xmm2, xmm3    # xmm2 += xmm3
    movsd   [rbx + r15], xmm2   # store back to B[i][j]

    inc     rdx            # j += 1
    cmp     rdx, r9
    jl      .loop_k_scalar_inner

.next_k:
    inc     rcx            # k += 1
    # Update rsi (A base for col i) by m*8
    lea     rsi, [rsi + r8*8]
    # Update r14 (B_k base) by n*8
    lea     r14, [r14 + r9*8]
    jmp     .loop_k

.alpha_phase:
    # Multiply row i of B by alpha
    # rbx = &B[i][0]

    # Vector loop over j
    xor     rdx, rdx       # rdx = j = 0

    test    r13, r13
    je      .loop_alpha_scalar

.loop_alpha_vec:
    cmp     rdx, r13
    jge     .loop_alpha_scalar

    mov     r15, rdx
    shl     r15, 3         # r15 = j * 8

    vmovupd ymm2, [rbx + r15]
    vmulpd  ymm2, ymm2, ymm0
    vmovupd [rbx + r15], ymm2

    add     rdx, 4
    cmp     rdx, r13
    jl      .loop_alpha_vec

.loop_alpha_scalar:
    # Scalar loop over j
    mov     rdx, r13       # rdx = n_aligned
    cmp     rdx, r9
    jge     .next_i        # if n_aligned >= n, done

.loop_alpha_scalar_inner:
    cmp     rdx, r9
    jge     .next_i

    mov     r15, rdx
    shl     r15, 3         # r15 = j * 8

    movsd   xmm1, [rbx + r15]
    vmulpd  xmm1, xmm1, xmm0
    movsd   [rbx + r15], xmm1

    inc     rdx
    cmp     rdx, r9
    jl      .loop_alpha_scalar_inner

.next_i:
    inc     rax            # i += 1
    cmp     rax, r8
    jl      .loop_i

.done:
    ret
