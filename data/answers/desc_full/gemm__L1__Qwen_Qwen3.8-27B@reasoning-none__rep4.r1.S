    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# Args (System V AMD64):
#   rdi  = ni
#   rsi  = nj
#   rdx  = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx  = C
#   r8   = A
#   r9   = B
#
# Memory layout (row-major):
#   C[i][j] at C + (i*nj + j) * 8
#   A[i][k] at A + (i*nk + k) * 8
#   B[k][j] at B + (k*nj + j) * 8
#
# Algorithm:
# for i in 0..ni-1:
#   for j in 0..nj-1:
#     C[i][j] *= beta
#   for k in 0..nk-1:
#     aik = A[i][k] * alpha
#     for j in 0..nj-1:
#       C[i][j] += aik * B[k][j]

gemm:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r11

    # Save input values to callee-saved registers
    mov     r14q, rdi     # r14 = ni
    mov     r15q, rsi     # r15 = nj
    mov     r11q, rdx     # r11 = nk
    mov     r12q, rcx     # r12 = C
    mov     rbxq, r8      # rbx = A
    mov     r13q, r9      # r13 = B

    # xmm0 = alpha, xmm1 = beta

    # i = 0
    xor     ebp, ebp      # rbp = i

i_loop:
    cmp     r14q, rbp
    jge     done

    # For this i, compute C_row base = C + i * nj * 8
    # C_row = r12 + rbp * r15 * 8
    # Let's compute rbp * r15 first
    mov     raxq, rbp
    imul    raxq, r15q    # rax = i * nj
    shl     raxq, 3       # rax = i * nj * 8
    lea     rsiq, [r12q + rax]  # rsi = C_row base

    # Scale C[i][0..nj-1] by beta
    xor     ecx, ecx      # rcx = j

scale_loop:
    cmp     r15q, rcx
    jge     k_loop

    # C[i][j] = beta * C[i][j]
    # C[i][j] is at rsi + rcx*8
    movsd   xmm4, [rsi + rcx*8]
    mulsd   xmm4, xmm1    # xmm4 = C[i][j] * beta
    movsd   [rsi + rcx*8], xmm4
    inc     rcx
    jmp     scale_loop

k_loop:
    # k = 0
    xor     edi, edi      # rdi = k

    # For k loop, we need A[i][k] and B[k][*]
    # A_row base for i = A + i * nk * 8
    # A[i][k] = A_row + k*8
    # B[k][j] = B + (k*nj + j)*8

    # Compute A_i_base = A + i * nk * 8
    mov     raxq, rbp
    imul    raxq, r11q    # rax = i * nk
    shl     raxq, 3       # rax = i * nk * 8
    lea     r8q, [rbx + rax]  # r8 = A_i_base

    # B_row for k will be computed each k iteration

k_iter:
    cmp     r11q, rdi
    jge     i_inc

    # aik = A[i][k] * alpha
    # A[i][k] is at r8 + rdi*8
    movsd   xmm2, [r8 + rdi*8]
    mulsd   xmm2, xmm0    # xmm2 = A[i][k] * alpha

    # For each j, C[i][j] += xmm2 * B[k][j]
    # B[k][j] = r13 + (rdi * r15 + rcx) * 8
    # Let's precompute B_k_base = B + k * nj * 8
    mov     raxq, rdi
    imul    raxq, r15q    # rax = k * nj
    shl     raxq, 3       # rax = k * nj * 8
    lea     r9q, [r13 + rax]  # r9 = B_k_base

    # C_i_base = rsi (saved earlier)

    xor     ecx, ecx      # rcx = j

j_inner:
    cmp     r15q, rcx
    jge     k_inc

    # C[i][j] += xmm2 * B[k][j]
    # C[i][j] is at rsi + rcx*8
    # B[k][j] is at r9 + rcx*8
    movsd   xmm3, [r9 + rcx*8]   # xmm3 = B[k][j]
    mulsd   xmm3, xmm2            # xmm3 = B[k][j] * (A[i][k]*alpha)
    movsd   xmm4, [rsi + rcx*8]   # xmm4 = C[i][j]
    addsd   xmm4, xmm3            # xmm4 = C[i][j] + product
    movsd   [rsi + rcx*8], xmm4   # store back
    inc     rcx
    jmp     j_inner

k_inc:
    inc     rdi
    jmp     k_iter

i_inc:
    inc     rbp
    jmp     i_loop

done:
    pop     r11
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size gemm, .-gemm
