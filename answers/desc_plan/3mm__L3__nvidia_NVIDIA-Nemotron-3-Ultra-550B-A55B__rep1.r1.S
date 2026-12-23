.globl mm3
mm3:
    # Prologue: set up frame pointer and save callee-saved registers
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save sizes in callee-saved registers
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm, R9=E
    mov %r8,  %rbx    # nm
    mov %rdi, %r12    # ni
    mov %rsi, %r13    # nj
    mov %rdx, %r14    # nk
    mov %rcx, %r15    # nl
    # R9 = base_E (already in R9)

    # Stack arguments (relative to RBP after prologue):
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F, 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G

    ################################################################
    # First multiplication: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    ################################################################
    mov 16(%rbp), %r10      # row_A = A
    mov 24(%rbp), %r11      # base_B = B
    mov %r9, %rdi           # row_E = base_E
    mov %r12, %rcx          # i = ni

.L_i_loop_1:
    mov %r13, %rdx
    shr $2, %rdx            # vec_cnt = nj / 4
    test %rdx, %rdx
    jz .L_rem_j_1
    xor %r8, %r8            # col_off = 0

.L_vec_j_loop_1:
    mov %r11, %rsi          # row_B = base_B
    xor %rax, %rax          # k = 0
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0

.L_k_loop_1:
    vbroadcastsd (%r10,%rax,8), %ymm1     # A[i,k] broadcast
    vmovupd (%rsi,%r8), %ymm2             # B[k, j:j+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    lea (%rsi,%r13,8), %rsi               # row_B += nj*8
    inc %rax
    cmp %r14, %rax
    jl .L_k_loop_1

    vmovupd %ymm0, (%rdi,%r8)             # store to E
    add $32, %r8
    dec %rdx
    jnz .L_vec_j_loop_1

.L_rem_j_1:
    mov %r13, %rdx
    and $3, %rdx            # remainder = nj % 4
    test %rdx, %rdx
    jz .L_next_i_1

.L_rem_j_loop_1:
    mov %r11, %rsi          # row_B = base_B
    xor %rax, %rax          # k = 0
    xorpd %xmm0, %xmm0

.L_k_loop_1s:
    movsd (%r10,%rax,8), %xmm1
    mulsd (%rsi,%r8), %xmm1
    addsd %xmm1, %xmm0
    lea (%rsi,%r13,8), %rsi
    inc %rax
    cmp %r14, %rax
    jl .L_k_loop_1s

    movsd %xmm0, (%rdi,%r8)
    add $8, %r8
    dec %rdx
    jnz .L_rem_j_loop_1

.L_next_i_1:
    lea (%r10,%r14,8), %r10     # row_A += nk*8
    lea (%rdi,%r13,8), %rdi     # row_E += nj*8
    dec %rcx
    jnz .L_i_loop_1

    ################################################################
    # Second multiplication: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    ################################################################
    mov 40(%rbp), %r10      # row_C = C
    mov 48(%rbp), %r11      # base_D = D
    mov 32(%rbp), %r8       # row_F = F
    mov %r13, %rcx          # j = nj

.L_j_loop_2:
    mov %r15, %rdx
    shr $2, %rdx            # vec_cnt = nl / 4
    test %rdx, %rdx
    jz .L_rem_l_2
    xor %rdi, %rdi          # col_off = 0

.L_vec_l_loop_2:
    mov %r11, %rsi          # row_D = base_D
    xor %rax, %rax          # m = 0
    vxorpd %ymm0, %ymm0, %ymm0

.L_m_loop_2:
    vbroadcastsd (%r10,%rax,8), %ymm1     # C[j,m] broadcast
    vmovupd (%rsi,%rdi), %ymm2            # D[m, l:l+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    lea (%rsi,%r15,8), %rsi               # row_D += nl*8
    inc %rax
    cmp %rbx, %rax
    jl .L_m_loop_2

    vmovupd %ymm0, (%r8,%rdi)             # store to F
    add $32, %rdi
    dec %rdx
    jnz .L_vec_l_loop_2

.L_rem_l_2:
    mov %r15, %rdx
    and $3, %rdx            # remainder = nl % 4
    test %rdx, %rdx
    jz .L_next_j_2

.L_rem_l_loop_2:
    mov %r11, %rsi          # row_D = base_D
    xor %rax, %rax          # m = 0
    xorpd %xmm0, %xmm0

.L_m_loop_2s:
    movsd (%r10,%rax,8), %xmm1
    mulsd (%rsi,%rdi), %xmm1
    addsd %xmm1, %xmm0
    lea (%rsi,%r15,8), %rsi
    inc %rax
    cmp %rbx, %rax
    jl .L_m_loop_2s

    movsd %xmm0, (%r8,%rdi)
    add $8, %rdi
    dec %rdx
    jnz .L_rem_l_loop_2

.L_next_j_2:
    lea (%r10,%rbx,8), %r10     # row_C += nm*8
    lea (%r8,%r15,8), %r8       # row_F += nl*8
    dec %rcx
    jnz .L_j_loop_2

    ################################################################
    # Third multiplication: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    ################################################################
    mov %r9, %r9            # row_E = base_E (already in R9)
    mov 32(%rbp), %r8       # base_F = F
    mov 56(%rbp), %r10      # row_G = G
    mov %r12, %rcx          # i = ni

.L_i_loop_3:
    mov %r15, %rdx
    shr $2, %rdx            # vec_cnt = nl / 4
    test %rdx, %rdx
    jz .L_rem_l_3
    xor %rdi, %rdi          # col_off = 0

.L_vec_l_loop_3:
    mov %r8, %rsi           # row_F = base_F
    xor %rax, %rax          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0

.L_j_loop_3:
    vbroadcastsd (%r9,%rax,8), %ymm1      # E[i,j] broadcast
    vmovupd (%rsi,%rdi), %ymm2            # F[j, l:l+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    lea (%rsi,%r15,8), %rsi               # row_F += nl*8
    inc %rax
    cmp %r13, %rax
    jl .L_j_loop_3

    vmovupd %ymm0, (%r10,%rdi)            # store to G
    add $32, %rdi
    dec %rdx
    jnz .L_vec_l_loop_3

.L_rem_l_3:
    mov %r15, %rdx
    and $3, %rdx            # remainder = nl % 4
    test %rdx, %rdx
    jz .L_next_i_3

.L_rem_l_loop_3:
    mov %r8, %rsi           # row_F = base_F
    xor %rax, %rax          # j = 0
    xorpd %xmm0, %xmm0

.L_j_loop_3s:
    movsd (%r9,%rax,8), %xmm1
    mulsd (%rsi,%rdi), %xmm1
    addsd %xmm1, %xmm0
    lea (%rsi,%r15,8), %rsi
    inc %rax
    cmp %r13, %rax
    jl .L_j_loop_3s

    movsd %xmm0, (%r10,%rdi)
    add $8, %rdi
    dec %rdx
    jnz .L_rem_l_loop_3

.L_next_i_3:
    lea (%r9,%r13,8), %r9     # row_E += nj*8
    lea (%r10,%r15,8), %r10   # row_G += nl*8
    dec %rcx
    jnz .L_i_loop_3

    # Clean up AVX state
    vzeroupper

    # Epilogue: restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
