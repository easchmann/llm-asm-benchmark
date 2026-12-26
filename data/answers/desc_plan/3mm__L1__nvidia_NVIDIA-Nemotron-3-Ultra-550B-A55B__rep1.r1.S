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

    # ---- Zero E (ni rows, nj columns) ----
    mov     -8(%rbp), %r10          # E_base
    test    %rbx, %rbx
    jz      .L1_zero_done
    mov     %r12, %rax              # nj
    sal     $3, %rax                # row_stride_E = nj * 8
    mov     %rax, %r11              # save row_stride_E
    xor     %rsi, %rsi              # i = 0
.L1_zero_i:
    mov     %r10, %rdi              # row_E = E_base + i * row_stride_E
    imul    %r11, %rsi
    add     %r10, %rdi

    mov     %r12, %rcx
    and     $-4, %rcx               # vector_limit = nj & ~3
    xor     %r8, %r8                # j = 0
    test    %rcx, %rcx
    jz      .L1_zero_scalar
.L1_zero_vec:
    vmovupd %ymm0, (%rdi,%r8,8)
    add     $4, %r8
    cmp     %rcx, %r8
    jne     .L1_zero_vec

.L1_zero_scalar:
    cmp     %r12, %r8
    jge     .L1_zero_next_i
    movq    $0, (%rdi,%r8,8)
    inc     %r8
    jmp     .L1_zero_scalar

.L1_zero_next_i:
    inc     %rsi
    cmp     %rbx, %rsi
    jne     .L1_zero_i
.L1_zero_done:

    # ---- Compute E = A * B ----
    # A = [rbp+56], B = [rbp+64], E = -8(%rbp)
    # Dimensions: ni=rbx, nk=r13, nj=r12
    mov     56(%rbp), %r11          # A_base
    mov     64(%rbp), %r9           # B_base
    mov     -8(%rbp), %r10          # E_base

    # Precompute strides
    mov     %r13, %rax              # nk
    sal     $3, %rax                # row_stride_A = nk * 8
    mov     %rax, %rcx              # save in rcx
    mov     %r12, %rax              # nj
    sal     $3, %rax                # row_stride_B = row_stride_E = nj * 8
    mov     %rax, %rdx              # save in rdx

    xor     %rsi, %rsi              # i = 0
.L1_i_loop:
    # row_A = A_base + i * row_stride_A
    mov     %r11, %rdi
    imul    %rcx, %rsi
    add     %r11, %rdi
    # row_E = E_base + i * row_stride_E
    mov     %r10, %r8
    imul    %rdx, %rsi
    add     %r10, %r8

    xor     %rdi, %rdi              # k = 0 (reuse rdi)
.L1_k_loop:
    # Load A[i][k] and broadcast
    vmovsd  (%rsi,%rdi,8), %xmm1    # A[i][k] = row_A + k*8
    vbroadcastsd %xmm1, %ymm1

    # row_B = B_base + k * row_stride_B
    mov     %r9, %rax
    imul    %rdx, %rdi
    add     %r9, %rax

    # Vector loop over j
    mov     %r12, %rcx
    and     $-4, %rcx               # vector_limit (nj)
    xor     %r11, %r11              # j = 0
    test    %rcx, %rcx
    jz      .L1_scalar_j
.L1_vector_j:
    vmovupd (%rax,%r11,8), %ymm2    # B[k][j:j+4]
    vmovupd (%r8,%r11,8), %ymm3     # E[i][j:j+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3 # E += A[i][k] * B[k][j:j+4]
    vmovupd %ymm3, (%r8,%r11,8)
    add     $4, %r11
    cmp     %rcx, %r11
    jne     .L1_vector_j

.L1_scalar_j:
    cmp     %r12, %r11
    jge     .L1_next_k
    vmovsd  (%rax,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8,%r11,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r11,8)
    inc     %r11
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
    # Pointers: C=[rbp+80], D=[rbp+88], F=[rbp+72]
    # Dimensions: nj=r12, nm=r15, nl=r14

    # ---- Zero F ----
    mov     72(%rbp), %r10          # F_base
    test    %r12, %r12
    jz      .L2_zero_done
    mov     %r14, %rax              # nl
    sal     $3, %rax                # row_stride_F = nl * 8
    mov     %rax, %r11              # save row_stride_F
    xor     %rsi, %rsi              # i = 0
.L2_zero_i:
    mov     %r10, %rdi              # row_F = F_base + i * row_stride_F
    imul    %r11, %rsi
    add     %r10, %rdi

    mov     %r14, %rcx
    and     $-4, %rcx               # vector_limit
    xor     %r8, %r8                # j = 0
    test    %rcx, %rcx
    jz      .L2_zero_scalar
.L2_zero_vec:
    vmovupd %ymm0, (%rdi,%r8,8)
    add     $4, %r8
    cmp     %rcx, %r8
    jne     .L2_zero_vec

.L2_zero_scalar:
    cmp     %r14, %r8
    jge     .L2_zero_next_i
    movq    $0, (%rdi,%r8,8)
    inc     %r8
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

    # Strides: row_stride_C = nm*8, row_stride_D = row_stride_F = nl*8
    mov     %r15, %rax              # nm
    sal     $3, %rax
    mov     %rax, %rcx              # stride_C
    mov     %r14, %rax              # nl
    sal     $3, %rax
    mov     %rax, %rdx              # stride_D = stride_F

    xor     %rsi, %rsi              # i = 0
.L2_i_loop:
    # row_C = C_base + i * stride_C
    mov     %r11, %rdi
    imul    %rcx, %rsi
    add     %r11, %rdi
    # row_F = F_base + i * stride_F
    mov     %r10, %r8
    imul    %rdx, %rsi
    add     %r10, %r8

    xor     %rdi, %rdi              # k = 0
.L2_k_loop:
    vmovsd  (%rsi,%rdi,8), %xmm1    # C[i][k]
    vbroadcastsd %xmm1, %ymm1

    # row_D = D_base + k * stride_D
    mov     %r9, %rax
    imul    %rdx, %rdi
    add     %r9, %rax

    mov     %r14, %rcx
    and     $-4, %rcx               # vector_limit (nl)
    xor     %r11, %r11              # j = 0
    test    %rcx, %rcx
    jz      .L2_scalar_j
.L2_vector_j:
    vmovupd (%rax,%r11,8), %ymm2    # D[k][j:j+4]
    vmovupd (%r8,%r11,8), %ymm3     # F[i][j:j+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r8,%r11,8)
    add     $4, %r11
    cmp     %rcx, %r11
    jne     .L2_vector_j

.L2_scalar_j:
    cmp     %r14, %r11
    jge     .L2_next_k
    vmovsd  (%rax,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8,%r11,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r11,8)
    inc     %r11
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
    # Pointers: E=[rbp-8], F=[rbp+72], G=[rbp+96]
    # Dimensions: ni=rbx, nj=r12, nl=r14

    # ---- Zero G ----
    mov     96(%rbp), %r10          # G_base
    test    %rbx, %rbx
    jz      .L3_zero_done
    mov     %r14, %rax              # nl
    sal     $3, %rax                # row_stride_G = nl * 8
    mov     %rax, %r11              # save row_stride_G
    xor     %rsi, %rsi              # i = 0
.L3_zero_i:
    mov     %r10, %rdi              # row_G = G_base + i * row_stride_G
    imul    %r11, %rsi
    add     %r10, %rdi

    mov     %r14, %rcx
    and     $-4, %rcx               # vector_limit
    xor     %r8, %r8                # j = 0
    test    %rcx, %rcx
    jz      .L3_zero_scalar
.L3_zero_vec:
    vmovupd %ymm0, (%rdi,%r8,8)
    add     $4, %r8
    cmp     %rcx, %r8
    jne     .L3_zero_vec

.L3_zero_scalar:
    cmp     %r14, %r8
    jge     .L3_zero_next_i
    movq    $0, (%rdi,%r8,8)
    inc     %r8
    jmp     .L3_zero_scalar

.L3_zero_next_i:
    inc     %rsi
    cmp     %rbx, %rsi
    jne     .L3_zero_i
.L3_zero_done:

    # ---- Compute G = E * F ----
    # Register allocation for this phase:
    # rsi = i, rdi = row_E, r8 = row_G, r9 = F_base, r10 = G_base
    # rcx = stride_E, rdx = stride_F = stride_G
    # r13 = k (since nk not used here), r12 = nj (k limit), r14 = nl (j limit)
    # r11 = vec_limit (nl & ~3), rcx = j counter (reused after stride_E not needed in inner loop)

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
    mov     %r11, %rdi
    imul    %rcx, %rsi
    add     %r11, %rdi
    # row_G = G_base + i * stride_G
    mov     %r10, %r8
    imul    %rdx, %rsi
    add     %r10, %r8

    xor     %r13, %r13              # k = 0 (use r13 for k)
.L3_k_loop:
    vmovsd  (%rdi,%r13,8), %xmm1    # E[i][k]
    vbroadcastsd %xmm1, %ymm1

    # row_F = F_base + k * stride_F
    mov     %r9, %rax
    imul    %rdx, %r13
    add     %r9, %rax

    mov     %r14, %r11              # nl -> r11
    and     $-4, %r11               # vec_limit = nl & ~3 (in r11)
    xor     %rcx, %rcx              # j = 0 (reuse rcx for j)
    test    %r11, %r11
    jz      .L3_scalar_j
.L3_vector_j:
    vmovupd (%rax,%rcx,8), %ymm2    # F[k][j:j+4]
    vmovupd (%r8,%rcx,8), %ymm3     # G[i][j:j+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r8,%rcx,8)
    add     $4, %rcx
    cmp     %r11, %rcx
    jne     .L3_vector_j

.L3_scalar_j:
    cmp     %r14, %rcx
    jge     .L3_next_k
    vmovsd  (%rax,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8,%rcx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rcx,8)
    inc     %rcx
    jmp     .L3_scalar_j

.L3_next_k:
    inc     %r13
    cmp     %r12, %r13              # k < nj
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
