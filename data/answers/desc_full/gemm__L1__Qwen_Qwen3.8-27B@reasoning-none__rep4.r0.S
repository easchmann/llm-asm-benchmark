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
    
    # Save input values to callee-saved registers
    mov     r14, rdi      # r14 = ni
    mov     r15, rsi      # r15 = nj
    mov     r11, rdx      # r11 = nk (r11 is callee-saved, we didn't push it... let me push it)
    
    # Oops, r11 is callee-saved, I need to push it. Let me fix the prologue.
    
    # Actually, let me just push r11 too.
    # But I already have the push sequence. Let me just not use r11 or push it.
    # Let me use rdx directly since it's caller-saved and I've saved what I need.
    
    # Let me restart the register plan properly:
    # I'll push: rbp, rbx, r12, r13, r14, r15, r11
    # And use:
    #   r14 = ni
    #   r15 = nj
    #   r11 = nk
    #   r12 = C_base
    #   rbx = A_base
    #   r13 = B_base
    #   rbp = i loop counter
    #   rcx = j loop counter
    #   rdi = k loop counter (caller-saved, but we're done with rdi after saving to r14)
    #   xmm0 = alpha
    #   xmm1 = beta
    #   xmm2 = temp (A[i][k] * alpha)
    #   xmm3 = temp (B[k][j])
    #   xmm4 = temp (C[i][j])
    
    # Let me redo the prologue:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    
    # Start fresh
    mov     r14, rdi      # r14 = ni
    mov     r15, rsi      # r15 = nj
    mov     r11, rdx      # r11 = nk  -- but r11 isn't pushed! 
    
    # I need to push r11. Let me just use a different register for nk.
    # Let me use r12 for C, rbx for A, r13 for B, r14 for ni, r15 for nj, r10 for nk (r10 is callee-saved, need to push)
    
    # Ugh. Let me just write it correctly:

    # Clean prologue:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r11
    push    r10

    mov     r14, rdi      # r14 = ni
    mov     r15, rsi      # r15 = nj
    mov     r11, rdx      # r11 = nk
    mov     r12, rcx      # r12 = C
    mov     rbx, r8       # rbx = A
    mov     r13, r9       # r13 = B
    # r10 is available for scratch

    # xmm0 = alpha, xmm1 = beta

    # i = 0
    xor     ebp, ebp      # rbp = i

i_loop:
    cmp     r14, rbp
    jge     done

    # For this i, compute C_row base = C + i * nj * 8
    # C_row = r12 + rbp * r15 * 8
    # Let's compute rbp * r15 first
    mov     rax, rbp
    imul    rax, r15      # rax = i * nj
    shl     rax, 3        # rax = i * nj * 8
    lea     r10, [r12 + rax]  # r10 = C_row base

    # Scale C[i][0..nj-1] by beta
    xor     ecx, ecx      # rcx = j

scale_loop:
    cmp     r15, rcx
    jge     k_loop

    # C[i][j] = beta * C[i][j]
    # C[i][j] is at r10 + rcx*8
    movsd   xmm4, [r10 + rcx*8]
    mulsd   xmm4, xmm1    # xmm4 = C[i][j] * beta
    movsd   [r10 + rcx*8], xmm4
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
    mov     rax, rbp
    imul    rax, r11      # rax = i * nk
    shl     rax, 3        # rax = i * nk * 8
    lea     r10, [rbx + rax]  # r10 = A_i_base

    # B_row for k will be computed each k iteration

k_iter:
    cmp     r11, rdi
    jge     i_inc

    # aik = A[i][k] * alpha
    # A[i][k] is at r10 + rdi*8
    movsd   xmm2, [r10 + rdi*8]
    mulsd   xmm2, xmm0    # xmm2 = A[i][k] * alpha

    # For each j, C[i][j] += xmm2 * B[k][j]
    # B[k][j] = r13 + (rdi * r15 + rcx) * 8
    # Let's precompute B_k_base = B + k * nj * 8
    mov     rax, rdi
    imul    rax, r15      # rax = k * nj
    shl     rax, 3        # rax = k * nj * 8
    lea     r10, [r13 + rax]  # r10 = B_k_base

    # C_i_base = C + i * nj * 8, we need to recompute or save it
    # Let me save C_i_base in a register. I'll use rsi... no, let me use another approach.
    # Actually, let me recompute C_i_base each k iteration, or better, save it before the k loop.
    
    # Let me restructure: save C_i_base before k loop.
    
    # I'll use a different register. Let me use rsi for C_i_base (it's caller-saved, free).
    
    # Recompute C_i_base:
    mov     rax, rbp
    imul    rax, r15      # rax = i * nj
    shl     rax, 3        # rax = i * nj * 8
    lea     rsi, [r12 + rax]  # rsi = C_i_base

    xor     ecx, ecx      # rcx = j

j_inner:
    cmp     r15, rcx
    jge     k_inc

    # C[i][j] += xmm2 * B[k][j]
    # C[i][j] is at rsi + rcx*8
    # B[k][j] is at r10 + rcx*8
    movsd   xmm3, [r10 + rcx*8]  # xmm3 = B[k][j]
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
    pop     r10
    pop     r11
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size gemm, .-gemm
