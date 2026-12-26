.globl mm2
mm2:
    # Prologue: save callee-saved registers and allocate stack frame
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp            # 48 bytes for locals (keeps 16-byte alignment)

    # Save scalar arguments (alpha, beta) to stack
    movsd   %xmm0, (%rsp)        # alpha
    movsd   %xmm1, 8(%rsp)       # beta

    # Load remaining arguments from stack (original RSP = current RSP + 96)
    movq    104(%rsp), %rbx      # B
    movq    112(%rsp), %r11      # C
    movq    120(%rsp), %rbp      # D

    # Move register arguments to callee-saved registers
    movq    %rdi, %r12           # ni
    movq    %rsi, %r13           # nj
    movq    %rdx, %r14           # nk
    movq    %rcx, %r15           # nl

    # Save tmp base and set up base pointers
    movq    %r8, 32(%rsp)        # save tmp base
    movq    %r8, %r8             # tmp base -> R8
    movq    %r9, %r9             # A base -> R9
    movq    %rbx, %r10           # B base -> R10
    movq    %rbp, %rbx           # D base -> RBX (RBP will be reused)

    # Broadcast alpha and beta to YMM registers for vector operations
    vbroadcastsd (%rsp), %ymm2   # alpha_vec (4x double)
    vbroadcastsd 8(%rsp), %ymm3  # beta_vec  (4x double)
    movsd   (%rsp), %xmm4        # alpha_scalar
    movsd   8(%rsp), %xmm5       # beta_scalar

    # Compute strides in bytes
    mov     %r14, %rsi           # nk
    shl     $3, %rsi             # RSI = nk*8 (A row stride)
    mov     %r13, %rdi           # nj
    shl     $3, %rdi             # RDI = nj*8 (B/tmp row stride)

    # Save C base and nl for Phase 2
    movq    %r11, 16(%rsp)       # save C base
    movq    %r15, 24(%rsp)       # save nl

    # Precompute vector loop limit for nj (bytes) for Phase 1
    mov     %r13, %r15           # nj
    and     $-4, %r15            # round down to multiple of 4
    shl     $3, %r15             # R15 = (nj & -4) * 8 (byte limit for vector loop)

    # Zero RAX for i-loop index
    xor     %rax, %rax

# ============================================================
# Phase 1: tmp = alpha * A * B
# ============================================================
.L_phase1_i_loop:
    cmp     %r12, %rax
    jge     .L_phase1_done

    # Zero tmp row (R8 points to current tmp row)
    xor     %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_tmp_vec:
    cmp     %r15, %rcx
    jge     .L_zero_tmp_scalar
    vmovupd %ymm0, (%r8,%rcx)
    add     $32, %rcx
    jmp     .L_zero_tmp_vec
.L_zero_tmp_scalar:
    cmp     %rdi, %rcx           # compare with nj*8 (byte limit)
    jge     .L_zero_tmp_done
    vmovsd  %xmm0, (%r8,%rcx)
    add     $8, %rcx
    jmp     .L_zero_tmp_scalar
.L_zero_tmp_done:

    # k-loop over nk (element index)
    xor     %rcx, %rcx
.L_phase1_k_loop:
    cmp     %r14, %rcx
    jge     .L_phase1_k_done

    # Load A[i][k] and compute a_scaled = alpha * A[i][k]
    vmovsd  (%r9,%rcx,8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0       # a_scaled in xmm0

    # Broadcast a_scalar to YMM4 (4 copies)
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm4

    # Vector j-loop over B[k][j] and tmp[i][j]
    xor     %rdx, %rdx
.L_phase1_j_vec:
    cmp     %r15, %rdx
    jge     .L_phase1_j_scalar
    vmovupd (%r10,%rdx), %ymm5        # load B[k][j:j+3]
    vmovupd (%r8,%rdx), %ymm6         # load tmp[i][j:j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm6   # tmp = a_scaled * B + tmp
    vmovupd %ymm6, (%r8,%rdx)         # store tmp
    add     $32, %rdx
    jmp     .L_phase1_j_vec

.L_phase1_j_scalar:
    # Remainder elements (1-3)
    mov     %r13, %rbp
    sub     %r15, %rbp
    shr     $3, %rbp                  # count = (nj - (nj&-4))
    test    %rbp, %rbp
    jz      .L_phase1_j_scalar_done
.L_phase1_j_scalar_loop:
    vmovsd  (%r10,%rdx), %xmm5
    vmovsd  (%r8,%rdx), %xmm6
    vfmadd231sd %xmm0, %xmm5, %xmm6
    vmovsd  %xmm6, (%r8,%rdx)
    add     $8, %rdx
    dec     %rbp
    jnz     .L_phase1_j_scalar_loop
.L_phase1_j_scalar_done:

    add     $1, %rcx                  # next k (element index)
    jmp     .L_phase1_k_loop
.L_phase1_k_done:

    # Advance to next row of A and tmp
    add     %rsi, %r9                 # R9 += nk*8
    add     %rdi, %r8                 # R8 += nj*8
    add     $1, %rax                  # next i
    jmp     .L_phase1_i_loop
.L_phase1_done:

# ============================================================
# Phase 2: D = beta * D + tmp * C
# ============================================================
    # Restore saved values for Phase 2
    movq    24(%rsp), %r15            # nl
    movq    32(%rsp), %r8             # tmp base

    # Compute strides for Phase 2
    mov     %r15, %rsi                # nl
    shl     $3, %rsi                  # RSI = nl*8 (C/D row stride)
    mov     %r13, %rbp                # nj
    shl     $3, %rbp                  # RBP = nj*8 (tmp row stride)

    # Precompute vector loop limit for nl (bytes)
    mov     %r15, %r14                # nl
    and     $-4, %r14
    shl     $3, %r14                  # R14 = (nl & -4) * 8

    # Set up row pointers
    mov     %r8, %r10                 # R10 = tmp row pointer
    mov     %rbx, %rdi                # RDI = D row pointer

    xor     %rax, %rax                # i index
.L_phase2_i_loop:
    cmp     %r12, %rax
    jge     .L_phase2_done

    # Reload C base for this i
    movq    16(%rsp), %r11            # C base
    mov     %r11, %r9                 # R9 = current C row pointer

    # Scale D row by beta (vector + scalar)
    xor     %rcx, %rcx
.L_phase2_scale_vec:
    cmp     %r14, %rcx
    jge     .L_phase2_scale_scalar
    vmovupd (%rdi,%rcx), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx)
    add     $32, %rcx
    jmp     .L_phase2_scale_vec
.L_phase2_scale_scalar:
    mov     %r15, %rdx
    sub     %r14, %rdx
    shr     $3, %rdx                  # remainder count
    test    %rdx, %rdx
    jz      .L_phase2_scale_done
.L_phase2_scale_scalar_loop:
    vmovsd  (%rdi,%rcx), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx)
    add     $8, %rcx
    dec     %rdx
    jnz     .L_phase2_scale_scalar_loop
.L_phase2_scale_done:

    # k-loop over tmp columns / C rows
    xor     %rcx, %rcx                # k index (element)
.L_phase2_k_loop:
    cmp     %r13, %rcx
    jge     .L_phase2_k_done

    # Load tmp[i][k] (scalar)
    vmovsd  (%r10,%rcx,8), %xmm0
    # Broadcast to YMM4
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm4

    # Vector j-loop over C[k][j] and D[i][j]
    xor     %rdx, %rdx
.L_phase2_j_vec:
    cmp     %r14, %rdx
    jge     .L_phase2_j_scalar
    vmovupd (%r9,%rdx), %ymm5         # load C[k][j:j+3]
    vmovupd (%rdi,%rdx), %ymm6        # load D[i][j:j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm6   # D = tmp_ik * C + D
    vmovupd %ymm6, (%rdi,%rdx)        # store D
    add     $32, %rdx
    jmp     .L_phase2_j_vec

.L_phase2_j_scalar:
    mov     %r15, %r11
    sub     %r14, %r11
    shr     $3, %r11                  # remainder count
    test    %r11, %r11
    jz      .L_phase2_j_scalar_done
.L_phase2_j_scalar_loop:
    vmovsd  (%r9,%rdx), %xmm5
    vmovsd  (%rdi,%rdx), %xmm6
    vfmadd231sd %xmm0, %xmm5, %xmm6
    vmovsd  %xmm6, (%rdi,%rdx)
    add     $8, %rdx
    dec     %r11
    jnz     .L_phase2_j_scalar_loop
.L_phase2_j_scalar_done:

    add     %rsi, %r9                 # advance C row pointer by nl*8
    add     $1, %rcx                  # next k
    jmp     .L_phase2_k_loop
.L_phase2_k_done:

    # Advance to next row of tmp and D
    add     %rbp, %r10                # R10 += nj*8
    add     %rsi, %rdi                # RDI += nl*8
    add     $1, %rax                  # next i
    jmp     .L_phase2_i_loop
.L_phase2_done:

# ============================================================
# Epilogue
# ============================================================
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
