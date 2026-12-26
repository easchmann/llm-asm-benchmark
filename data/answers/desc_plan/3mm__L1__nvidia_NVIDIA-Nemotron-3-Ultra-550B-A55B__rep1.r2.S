.text
.globl mm3
.type mm3, @function

mm3:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers and set up frame pointer
    # ------------------------------------------------------------
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp

    # Save E pointer (from R9) to [rbp-8]
    mov     %r9, -8(%rbp)

    # Move integer arguments to callee-saved registers
    mov     %rdi, %rbx      # ni
    mov     %rsi, %r12      # nj
    mov     %rdx, %r13      # nk
    mov     %rcx, %r14      # nl
    mov     %r8,  %r15      # nm

    # Stack arguments (after return address + 6 pushes = 48 bytes offset):
    # [rbp+56] = A, [rbp+64] = B, [rbp+72] = F
    # [rbp+80] = C, [rbp+88] = D, [rbp+96] = G

    # Zero vector in YMM0
    vxorpd  %ymm0, %ymm0, %ymm0

    # ============================================================
    # 1) E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    # Registers:
    #   RBX = ni, R12 = nj, R13 = nk
    #   R11 = A_base, R9 = B_base, R10 = E_base
    #   RCX = stride_A (nk*8), RDX = stride_B = stride_E (nj*8)
    #   RSI = i, RDI = k, R8 = row_E, RAX = row_A / row_B, R11 = j (inner)

    # ---- Zero E ----
    mov     -8(%rbp), %r10          # E_base
    test    %rbx, %rbx
    jz      .L1_zero_done
    mov     %r12, %rax
    sal     $3, %rax                # stride_E = nj * 8
    mov     %rax, %rdx              # save stride_E
    xor     %rsi, %rsi              # i = 0
.L1_zero_i:
    mov     %r10, %r8               # row_E = E_base
    imul    %rdx, %rsi
    add     %r10, %r8

    mov     %r12, %rcx
    and     $-4, %rcx               # vector_limit
    xor     %r11, %r11              # j = 0
    test    %rcx, %rcx
    jz      .L1_zero_scalar
.L1_zero_vec:
    vmovupd %ymm0, (%r8,%r11,8)
    add     $4, %r11
    cmp     %rcx, %r11
    jne     .L1_zero_vec

.L1_zero_scalar:
    cmp     %r12, %r11
    jge     .L1_zero_next_i
    movq    $0, (%r8,%r11,8)
    inc     %r11
    jmp     .L1_zero_scalar

.L1_zero_next_i:
    inc     %rsi
    cmp     %rbx, %rsi
    jne     .L1_zero_i
.L1_zero_done:

    # ---- Compute E = A * B ----
    mov     56(%rbp), %r11          # A_base
    mov     64(%rbp), %r9           # B_base
    mov     -8(%rbp), %r10          # E_base

    mov     %r13, %rax              # nk
    sal     $3, %rax
    mov     %rax, %rcx              # stride_A = nk*8
    mov     %r12, %rax              # nj
    sal     $3, %rax
    mov     %rax, %rdx              # stride_B = stride_E = nj*8

    xor     %rsi, %rsi              # i = 0
.L1_i_loop:
    # row_A = A_base + i * stride_A
    mov     %r11, %rax
    imul    %rcx, %rsi
    add     %r11, %rax
    # row_E = E_base + i * stride_E
    mov     %r10, %r8
    imul    %rdx, %rsi
    add     %r10, %r8

    xor     %rdi, %rdi              # k = 0
.L1_k_loop:
    # Load A[i][k] and broadcast
    vmovsd  (%rax,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # row_B = B_base + k * stride_B
    mov     %r9, %r9                # B_base still in r9? Wait, we need to preserve B_base.
    # Better: compute row_B in R9, but we need B_base for next k.
    # Use R9 for row_B, but save B_base elsewhere? 
    # Actually, we can compute row_B in RAX (free after row_A used), but row_A needed for next k? No, row_A same for all k.
    # row_A in RAX, we need it for vmovsd (%rax,%rdi,8). So RAX must hold row_A.
    # Compute row_B in R11 (free after A_base not needed in k-loop).
    mov     %r9, %r11               # r11 = B_base (temporarily)
    imul    %rdx, %rdi
    add     %r9, %r11               # r11 = row_B

    # Vector loop over j
    mov     %r12, %rcx
    and     $-4, %rcx               # vector_limit (nj)
    xor     %r9, %r9                # j = 0 (reuse r9)
    test    %rcx, %rcx
    jz      .L1_scalar_j
.L1_vector_j:
    vmovupd (%r11,%r9,8), %ymm2     # B[k][j:j+4]
    vmovupd (%r8,%r9,8), %ymm3      # E[i][j:j+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3 # E += A[i][k] * B[k][j:j+4]
    vmovupd %ymm3, (%r8,%r9,8)
    add     $4, %r9
    cmp     %rcx, %r9
    jne     .L1_vector_j

.L1_scalar_j:
    cmp     %r12, %r9
    jge     .L1_next_k
    vmovsd  (%r11,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8,%r9,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r9,8)
    inc     %r9
    jmp     .L1_scalar_j

.L1_next_k:
    inc     %rdi
    cmp     %r13, %rdi
    jne     .L1_k_loop

    inc     %rsi
    cmp     %rbx, %rsi
    jne     .L1_i_loop

    # ============================================================
    # 2) F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    # Registers:
    #   R12 = nj, R15 = nm, R14 = nl
    #   R11 = C_base, R9 = D_base, R10 = F_base
    #   RCX = stride_C (nm*8), RDX = stride_D = stride_F (nl*8)
    #   RSI = i, RDI = k, R8 = row_F, RAX = row_C / row_D, R11 = j (inner)

    # ---- Zero F ----
    mov     72(%rbp), %r10          # F_base
    test    %r12, %r12
    jz      .L2_zero_done
    mov     %r14, %rax
    sal     $3, %rax                # stride_F = nl * 8
    mov     %rax, %rdx              # save stride_F
    xor     %rsi, %rsi              # i = 0
.L2_zero_i:
    mov     %r10, %r8               # row_F
    imul    %rdx, %rsi
    add     %r10, %r8

    mov     %r14, %rcx
    and     $-4, %rcx               # vector_limit
    xor     %r11, %r11              # j = 0
    test    %rcx, %rcx
    jz      .L2_zero_scalar
.L2_zero_vec:
    vmovupd %ymm0, (%r8,%r11,8)
    add     $4, %r11
    cmp     %rcx, %r11
    jne     .L2_zero_vec

.L2_zero_scalar:
    cmp     %r14, %r11
    jge     .L2_zero_next_i
    movq    $0, (%r8,%r11,8)
    inc     %r11
    jmp     .L2_zero_scalar

.L2_zero_next_i:
    inc     %rsi
    cmp     %r12, %rsi
    jne     .L2_zero_i
.L2_zero_done:

    # ---- Compute F = C * D ----
    mov     80(%rbp), %r11          # C_base
    mov     88(%rbp), %r9           # D_base
    mov     72(%rbp), %r10          # F_base

    mov     %r15, %rax              # nm
    sal     $3, %rax
    mov     %rax, %rcx              # stride_C = nm*8
    mov     %r14, %rax              # nl
    sal     $3, %rax
    mov     %rax, %rdx              # stride_D = stride_F = nl*8

    xor     %rsi, %rsi              # i = 0
.L2_i_loop:
    # row_C = C_base + i * stride_C
    mov     %r11, %rax
    imul    %rcx, %rsi
    add     %r11, %rax
    # row_F = F_base + i * stride_F
    mov     %r10, %r8
    imul    %rdx, %rsi
    add     %r10, %r8

    xor     %rdi, %rdi              # k = 0
.L2_k_loop:
    vmovsd  (%rax,%rdi,8), %xmm1    # C[i][k]
    vbroadcastsd %xmm1, %ymm1

    # row_D = D_base + k * stride_D
    mov     %r9, %r11               # r11 = D_base (temporarily)
    imul    %rdx, %rdi
    add     %r9, %r11               # r11 = row_D

    mov     %r14, %rcx
    and     $-4, %rcx               # vector_limit (nl)
    xor     %r9, %r9                # j = 0 (reuse r9)
    test    %rcx, %rcx
    jz      .L2_scalar_j
.L2_vector_j:
    vmovupd (%r11,%r9,8), %ymm2     # D[k][j:j+4]
    vmovupd (%r8,%r9,8), %ymm3      # F[i][j:j+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r8,%r9,8)
    add     $4, %r9
    cmp     %rcx, %r9
    jne     .L2_vector_j

.L2_scalar_j:
    cmp     %r14, %r9
    jge     .L2_next_k
    vmovsd  (%r11,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8,%r9,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r9,8)
    inc     %r9
    jmp     .L2_scalar_j

.L2_next_k:
    inc     %rdi
    cmp     %r15, %rdi
    jne     .L2_k_loop

    inc     %rsi
    cmp     %r12, %rsi
    jne     .L2_i_loop

    # ============================================================
    # 3) G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    # Registers:
    #   RBX = ni, R12 = nj, R14 = nl
    #   R11 = E_base, R9 = F_base, R10 = G_base
    #   RCX = stride_E (nj*8), RDX = stride_F = stride_G (nl*8)
    #   RSI = i, RDI = k, R8 = row_G, RAX = row_E / row_F, R11 = j (inner)

    # ---- Zero G ----
    mov     96(%rbp), %r10          # G_base
    test    %rbx, %rbx
    jz      .L3_zero_done
    mov     %r14, %rax
    sal     $3, %rax                # stride_G = nl * 8
    mov     %rax, %rdx              # save stride_G
    xor     %rsi, %rsi              # i = 0
.L3_zero_i:
    mov     %r10, %r8               # row_G
    imul    %rdx, %rsi
    add     %r10, %r8

    mov     %r14, %rcx
    and     $-4, %rcx               # vector_limit
    xor     %r11, %r11              # j = 0
    test    %rcx, %rcx
    jz      .L3_zero_scalar
.L3_zero_vec:
    vmovupd %ymm0, (%r8,%r11,8)
    add     $4, %r11
    cmp     %rcx, %r11
    jne     .L3_zero_vec

.L3_zero_scalar:
    cmp     %r14, %r11
    jge     .L3_zero_next_i
    movq    $0, (%r8,%r11,8)
    inc     %r11
    jmp     .L3_zero_scalar

.L3_zero_next_i:
    inc     %rsi
    cmp     %rbx, %rsi
    jne     .L3_zero_i
.L3_zero_done:

    # ---- Compute G = E * F ----
    mov     -8(%rbp), %r11          # E_base
    mov     72(%rbp), %r9           # F_base
    mov     96(%rbp), %r10          # G_base

    mov     %r12, %rax              # nj
    sal     $3, %rax
    mov     %rax, %rcx              # stride_E = nj*8
    mov     %r14, %rax              # nl
    sal     $3, %rax
    mov     %rax, %rdx              # stride_F = stride_G = nl*8

    xor     %rsi, %rsi              # i = 0
.L3_i_loop:
    # row_E = E_base + i * stride_E
    mov     %r11, %rax
    imul    %rcx, %rsi
    add     %r11, %rax
    # row_G = G_base + i * stride_G
    mov     %r10, %r8
    imul    %rdx, %rsi
    add     %r10, %r8

    xor     %rdi, %rdi              # k = 0
.L3_k_loop:
    vmovsd  (%rax,%rdi,8), %xmm1    # E[i][k]
    vbroadcastsd %xmm1, %ymm1

    # row_F = F_base + k * stride_F
    mov     %r9, %r11               # r11 = F_base (temporarily)
    imul    %rdx, %rdi
    add     %r9, %r11               # r11 = row_F

    mov     %r14, %rcx
    and     $-4, %rcx               # vector_limit (nl)
    xor     %r9, %r9                # j = 0 (reuse r9)
    test    %rcx, %rcx
    jz      .L3_scalar_j
.L3_vector_j:
    vmovupd (%r11,%r9,8), %ymm2     # F[k][j:j+4]
    vmovupd (%r8,%r9,8), %ymm3      # G[i][j:j+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r8,%r9,8)
    add     $4, %r9
    cmp     %rcx, %r9
    jne     .L3_vector_j

.L3_scalar_j:
    cmp     %r14, %r9
    jge     .L3_next_k
    vmovsd  (%r11,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8,%r9,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r9,8)
    inc     %r9
    jmp     .L3_scalar_j

.L3_next_k:
    inc     %rdi
    cmp     %r12, %rdi              # k < nj
    jne     .L3_k_loop

    inc     %rsi
    cmp     %rbx, %rsi
    jne     .L3_i_loop

    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers and return
    # ------------------------------------------------------------
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm3, .-mm3
