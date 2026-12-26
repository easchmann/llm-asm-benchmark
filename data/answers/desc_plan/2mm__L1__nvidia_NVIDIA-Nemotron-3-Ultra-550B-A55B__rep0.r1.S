.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee‑saved registers and allocate locals
    # ------------------------------------------------------------
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp                  # 32 bytes for stride_A, C_base, D_base

    # ------------------------------------------------------------
    # Argument registers (System V AMD64 ABI)
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl
    # XMM0=alpha, XMM1=beta
    # R8=tmp, R9=A
    # Stack: [RSP+88]=B, [RSP+96]=C, [RSP+104]=D  (after pushes+locals)
    # ------------------------------------------------------------
    mov %rdi, %r12                 # R12 = ni
    mov %rsi, %r13                 # R13 = nj
    mov %rdx, %r14                 # R14 = nk
    mov %rcx, %r15                 # R15 = nl
    mov %r8, %rbx                  # RBX = tmp
    mov %r9, %rbp                  # RBP = A

    mov 88(%rsp), %r10             # R10 = B
    mov 96(%rsp), %r11             # R11 = C
    mov 104(%rsp), %r8             # R8  = D

    # Broadcast alpha/beta to YMM2/YMM3
    vbroadcastsd %xmm0, %ymm2      # YMM2 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm3      # YMM3 = beta  (all lanes)

    # Save C_base and D_base to stack locals
    mov %r11, 8(%rsp)              # [RSP+8]  = C_base
    mov %r8, 16(%rsp)              # [RSP+16] = D_base

    # stride_A = nk * 8
    mov %r14, %rax
    shl $3, %rax
    mov %rax, (%rsp)               # [RSP] = stride_A

    # stride_B = stride_tmp = nj * 8
    mov %r13, %rsi
    shl $3, %rsi                   # RSI = stride_B = stride_tmp

    # ============================================================
    # First multiplication:  tmp = alpha * A * B
    #   tmp[ni][nj]  A[ni][nk]  B[nk][nj]
    # ============================================================
    xor %rax, %rax                 # i = 0
.L_outer1:
    # A_row = A + i * stride_A
    mov %rbp, %r11                 # A base
    mov (%rsp), %rdx               # stride_A
    imul %rax, %rdx
    add %r11, %rdx
    mov %rdx, %r11                 # R11 = A_row

    # tmp_row = tmp + i * stride_tmp
    mov %rbx, %r8                  # tmp base
    mov %rsi, %rdx                 # stride_tmp
    imul %rax, %rdx
    add %r8, %rdx
    mov %rdx, %r8                  # R8 = tmp_row

    # Vector column count = nj / 4
    mov %r13, %r9
    shr $2, %r9
    test %r9, %r9
    jz .L_scalar1

    xor %rcx, %rcx                 # j_offset = 0 (bytes)
.L_vec1:
    vxorpd %ymm0, %ymm0, %ymm0     # accumulator = 0

    mov %r10, %rdi                 # B_row = B
    xor %rdx, %rdx                 # k = 0
.L_k1:
    # Load A[i][k] and broadcast
    movsd (%r11,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load B[k][j_offset .. j_offset+3]
    vmovupd (%rdi,%rcx), %ymm5

    # FMA: acc += A_ik * B_kj
    vfmadd231pd %ymm5, %ymm1, %ymm0

    add %rsi, %rdi                 # B_row += stride_B
    inc %rdx
    cmp %r14, %rdx                 # nk
    jl .L_k1

    # Scale by alpha
    vmulpd %ymm2, %ymm0, %ymm0

    # Store to tmp
    vmovupd %ymm0, (%r8,%rcx)

    add $32, %rcx                  # j_offset += 4*8
    dec %r9
    jnz .L_vec1

.L_scalar1:
    # Scalar remainder for nj % 4 != 0
    # RCX = byte offset = (nj & ~3)*8, limit = stride_B = nj*8 (in RSI)
    cmp %rsi, %rcx
    jge .L_next_i1

.L_scalar1_loop:
    vxorpd %xmm0, %xmm0, %xmm0     # sum = 0
    mov %r10, %rdi                 # B_row = B
    xor %rdx, %rdx                 # k = 0
.L_scalar1_k:
    movsd (%r11,%rdx,8), %xmm1     # A[i][k]
    movsd (%rdi,%rcx), %xmm5       # B[k][j]
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    add %rsi, %rdi                 # B_row += stride_B
    inc %rdx
    cmp %r14, %rdx
    jl .L_scalar1_k

    # Scale by alpha (alpha is in low 64 bits of XMM2)
    mulsd %xmm2, %xmm0

    movsd %xmm0, (%r8,%rcx)        # tmp[i][j]
    add $8, %rcx
    cmp %rsi, %rcx
    jl .L_scalar1_loop

.L_next_i1:
    inc %rax
    cmp %r12, %rax                 # ni
    jl .L_outer1

    # ============================================================
    # Second multiplication:  D = beta*D + tmp*C
    #   D[ni][nl]  tmp[ni][nj]  C[nj][nl]
    # ============================================================
    # Restore C_base, D_base
    mov 8(%rsp), %r11              # R11 = C_base
    mov 16(%rsp), %r8              # R8  = D_base (will be reloaded per i)

    # stride_C = stride_D = nl * 8
    mov %r15, %r9
    shl $3, %r9                    # R9 = stride_C

    # Vector column count for nl
    mov %r15, %r14
    shr $2, %r14                   # R14 = nl/4

    xor %rax, %rax                 # i = 0
.L_outer2:
    # tmp_row = tmp + i * stride_tmp
    mov %rbx, %r10                 # tmp base
    mov %rsi, %rdx                 # stride_tmp
    imul %rax, %rdx
    add %r10, %rdx
    mov %rdx, %r10                 # R10 = tmp_row

    # D_row = D_base + i * stride_D
    mov 16(%rsp), %rdi             # D_base
    mov %r9, %rdx                  # stride_D
    imul %rax, %rdx
    add %rdi, %rdx
    mov %rdx, %r8                  # R8 = D_row

    test %r14, %r14
    jz .L_scalar2

    xor %rcx, %rcx                 # j_offset = 0
.L_vec2:
    # Load D_vec and scale by beta
    vmovupd (%r8,%rcx), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0     # D_vec *= beta

    mov %r11, %rdi                 # C_row = C
    xor %rdx, %rdx                 # k = 0
.L_k2:
    # Load tmp[i][k] and broadcast
    movsd (%r10,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load C[k][j_offset .. j_offset+3]
    vmovupd (%rdi,%rcx), %ymm5

    # FMA: D_vec += tmp_ik * C_kj
    vfmadd231pd %ymm5, %ymm1, %ymm0

    add %r9, %rdi                  # C_row += stride_C
    inc %rdx
    cmp %r13, %rdx                 # nj
    jl .L_k2

    vmovupd %ymm0, (%r8,%rcx)      # Store D_vec

    add $32, %rcx
    dec %r14
    jnz .L_vec2

.L_scalar2:
    # Scalar remainder for nl % 4 != 0
    # RCX = byte offset, limit = stride_C (R9)
    cmp %r9, %rcx
    jge .L_next_i2

.L_scalar2_loop:
    # D[i][j] *= beta
    movsd (%r8,%rcx), %xmm0
    mulsd %xmm3, %xmm0             # beta in low 64 bits of YMM3

    mov %r11, %rdi                 # C_row = C
    xor %rdx, %rdx                 # k = 0
.L_scalar2_k:
    movsd (%r10,%rdx,8), %xmm1     # tmp[i][k]
    movsd (%rdi,%rcx), %xmm5       # C[k][j]
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    add %r9, %rdi                  # C_row += stride_C
    inc %rdx
    cmp %r13, %rdx                 # nj
    jl .L_scalar2_k

    movsd %xmm0, (%r8,%rcx)        # D[i][j]
    add $8, %rcx
    cmp %r9, %rcx
    jl .L_scalar2_loop

.L_next_i2:
    inc %rax
    cmp %r12, %rax                 # ni
    jl .L_outer2

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
