.text
.globl trmm

trmm:
    # System V x86-64 calling convention:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A (const double *)
    # rcx = B (double *)

    # Move arguments to caller-saved registers
    mov     r8, rdi       # r8 = m
    mov     r9, rsi       # r9 = n
    mov     r10, rdx      # r10 = A base pointer
    mov     r11, rcx      # r11 = B base pointer

    # Broadcast alpha to ymm0 for vector operations
    vmovddup ymm0, xmm0

    # Set up outer loop (i)
    mov     rax, 0        # i = 0
    mov     rcx, 0        # k = 0 (will be set to i+1 in each iteration)
    mov     rdx, 0        # j = 0

loop_i:
    cmp     rax, r8
    jge     .done         # if i >= m, done

    # Set up middle loop (k): k from i+1 to m-1
    mov     rcx, rax
    inc     rcx           # k = i + 1

    # Precompute base offsets for row i and row k in B
    # B_i_base = B + i*n
    mov     rsi, rax
    imul    rsi, r9       # rsi = i*n
    lea     rsi, [r11 + rsi*8]  # rsi = &B[i][0]

    # B_k_base = B + k*n
    mov     rdi, rcx
    imul    rdi, r9       # rdi = k*n
    lea     rdi, [r11 + rdi*8]  # rdi = &B[k][0]

    # Precompute A base offset for column i: A + i
    mov     r12, r10
    lea     r12, [r12 + rax*8]  # r12 = &A[0][i] (will add k*m*8 each time)

loop_k:
    cmp     rcx, r8
    jge     .alpha_phase   # if k >= m, skip to alpha phase

    # Current A pointer: &A[k][i] = A + (k*m + i) * 8
    # We have r12 = &A[0][i], so add k*m*8
    mov     rdx, rcx
    imul    rdx, r8       # rdx = k*m
    lea     rdx, [r12 + rdx*8]  # rdx = &A[k][i]

    # Load and broadcast A[k][i]
    vmovddup ymm1, qword [rdx]

    # Vector inner loop over j: j from 0 to n-1, step 4
    mov     r13, 0        # j = 0
    mov     r14, r9       # r14 = n (for comparison)
    and     r14, 0xFFFFFFFFFFFFFFFC   # r14 = n & ~3 (largest multiple of 4 <= n)

loop_j_vec:
    cmp     r13, r14
    jge     .loop_k_scalar   # if j >= n_aligned, go to scalar part

    # B_i[j] is at rsi + j*8
    # B_k[j] is at rdi + j*8
    mov     r15, r13
    shl     r15, 3        # r15 = j*8

    vmovupd ymm2, [rsi + r15]   # ymm2 = B[i][j..j+3]
    vmovupd ymm3, [rdi + r15]   # ymm3 = B[k][j..j+3]
    vmulpd  ymm3, ymm3, ymm1    # ymm3 = B[k][j..j+3] * A[k][i]
    vaddpd  ymm2, ymm2, ymm3    # ymm2 += ymm3
    vmovupd [rsi + r15], ymm2   # store back to B[i][j..j+3]

    add     r13, 4
    jmp     loop_j_vec

.loop_k_scalar:
    # Scalar inner loop over j: j from n_aligned to n-1
    cmp     r13, r9
    jge     .next_k

.loop_k_scalar_inner:
    cmp     r13, r9
    jge     .next_k

    mov     r15, r13
    shl     r15, 3        # r15 = j*8

    movsd   xmm1, [rsi + r15]   # xmm1 = B[i][j]
    movsd   xmm2, [rdi + r15]   # xmm2 = B[k][j]
    movsd   xmm3, [rdx]         # xmm3 = A[k][i]
    vmulpd  xmm2, xmm2, xmm3    # xmm2 = B[k][j] * A[k][i]
    vaddpd  xmm1, xmm1, xmm2    # xmm1 += xmm2
    movsd   [rsi + r15], xmm1   # store back to B[i][j]

    add     r13, 1
    jmp     .loop_k_scalar_inner

.next_k:
    # Advance to next k
    inc     rcx
    # Update B_k pointer: add n*8
    lea     rdi, [rdi + r9*8]
    # Update A pointer: add m*8
    lea     rdx, [rdx + r8*8]
    jmp     loop_k

.alpha_phase:
    # Now multiply row i of B by alpha
    # rsi = &B[i][0]
    mov     r13, 0        # j = 0
    mov     r14, r9       # r14 = n
    and     r14, 0xFFFFFFFFFFFFFFFC   # r14 = n & ~3

loop_alpha_vec:
    cmp     r13, r14
    jge     .loop_alpha_scalar

    mov     r15, r13
    shl     r15, 3        # r15 = j*8

    vmovupd ymm2, [rsi + r15]
    vmulpd  ymm2, ymm2, ymm0
    vmovupd [rsi + r15], ymm2

    add     r13, 4
    jmp     loop_alpha_vec

.loop_alpha_scalar:
    cmp     r13, r9
    jge     .next_i

.loop_alpha_scalar_inner:
    cmp     r13, r9
    jge     .next_i

    mov     r15, r13
    shl     r15, 3        # r15 = j*8

    movsd   xmm1, [rsi + r15]
    vmulpd  xmm1, xmm1, xmm0   # multiply by alpha (xmm0 is the scalar)
    movsd   [rsi + r15], xmm1

    add     r13, 1
    jmp     .loop_alpha_scalar_inner

.next_i:
    # Advance to next i
    inc     rax
    jmp     loop_i

.done:
    ret
