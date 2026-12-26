.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers and set up frame pointer
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save integer arguments into callee-saved registers
    mov     %rdi, %rbx        # ni
    mov     %rsi, %r12        # nj
    mov     %rdx, %r13        # nk
    mov     %rcx, %r14        # nl
    mov     %r8, %r15         # tmp
    # r9 = A (already in r9)
    # Load B, C, D from stack (8(%rbp) is return address, 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D)
    mov     16(%rbp), %r10    # B
    mov     24(%rbp), %r11    # C
    mov     32(%rbp), %rax    # D (will move to r9 later)

    # Save alpha and beta in xmm8/xmm9 and broadcast to ymm2/ymm3
    vmovsd  %xmm0, %xmm8      # alpha
    vmovsd  %xmm1, %xmm9      # beta
    vbroadcastsd %xmm8, %ymm2 # ymm2 = alpha
    vbroadcastsd %xmm9, %ymm3 # ymm3 = beta

    # ------------------------------------------------------------
    # First multiplication: tmp = alpha * A * B
    # tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    # ------------------------------------------------------------
    xor     %rax, %rax        # i = 0
.L_i_loop:
    cmp     %rbx, %rax
    jge     .L_i_loop_end

    # tmp_row = tmp + i * nj
    mov     %r15, %rdi
    imul    %r12, %rax, %rdx
    add     %rdx, %rdi

    # A_row = A + i * nk
    mov     %r9, %rsi
    imul    %r13, %rax, %rdx
    add     %rdx, %rsi

    # Compute nj_aligned = nj & ~15
    mov     %r12, %r8
    and     $~15, %r8         # r8 = largest multiple of 16 <= nj

    # Loop over j_block (0 to nj_aligned-1 step 16)
    xor     %rcx, %rcx        # j_block = 0
.L_j_block_loop:
    cmp     %r8, %rcx
    jge     .L_j_block_loop_end

    # Zero 4 YMM accumulators (ymm4-ymm7)
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    # Loop over k (0 to nk-1)
    xor     %rdx, %rdx        # k = 0
.L_k_loop:
    cmp     %r13, %rdx
    jge     .L_k_loop_end

    # Load a = A_row[k] and broadcast
    vmovsd  (%rsi, %rdx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # B_row = B + k * nj + j_block
    mov     %r10, %r8         # B
    imul    %r12, %rdx, %r9   # k * nj (r9 is scratch)
    add     %r9, %r8
    add     %rcx, %r8         # B_row + j_block

    # Load 4 vectors (16 doubles) from B
    vmovupd (%r8), %ymm8
    vmovupd 32(%r8), %ymm9
    vmovupd 64(%r8), %ymm10
    vmovupd 96(%r8), %ymm11

    # Multiply by a and accumulate (without FMA)
    vmulpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm0, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7

    inc     %rdx
    jmp     .L_k_loop
.L_k_loop_end:

    # Multiply accumulators by alpha
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm2, %ymm6, %ymm6
    vmulpd  %ymm2, %ymm7, %ymm7

    # Store to tmp_row + j_block
    lea     (%rdi, %rcx, 8), %r8
    vmovupd %ymm4, (%r8)
    vmovupd %ymm5, 32(%r8)
    vmovupd %ymm6, 64(%r8)
    vmovupd %ymm7, 96(%r8)

    add     $16, %rcx
    jmp     .L_j_block_loop
.L_j_block_loop_end:

    # Remainder loop for j (nj not multiple of 16)
    mov     %r8, %rcx         # j = nj_aligned
.L_j_remainder_loop:
    cmp     %r12, %rcx
    jge     .L_j_remainder_end

    # Scalar dot product for tmp[i][j]
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator
    xor     %r8, %r8        # k = 0
.L_k_scalar_loop:
    cmp     %r13, %r8
    jge     .L_k_scalar_loop_end
    vmovsd  (%rsi, %r8, 8), %xmm1          # A[i][k]
    mov     %r10, %r9
    imul    %r12, %r8, %r9                  # k * nj
    add     %rcx, %r9                        # + j
    vmovsd  (%r10, %r9, 8), %xmm2           # B[k][j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %r8
    jmp     .L_k_scalar_loop
.L_k_scalar_loop_end:
    vmulsd  %xmm8, %xmm0, %xmm0              # multiply by alpha
    vmovsd  %xmm0, (%rdi, %rcx, 8)           # store to tmp

    inc     %rcx
    jmp     .L_j_remainder_loop
.L_j_remainder_end:

    inc     %rax
    jmp     .L_i_loop
.L_i_loop_end:

    # ------------------------------------------------------------
    # Second multiplication: D = beta * D + tmp * C
    # D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    # ------------------------------------------------------------
    mov     %rax, %r9         # D pointer (was in rax)

    xor     %rax, %rax        # i = 0
.L_i_loop2:
    cmp     %rbx, %rax
    jge     .L_i_loop2_end

    # tmp_row = tmp + i * nj
    mov     %r15, %rdi
    imul    %r12, %rax, %rdx
    add     %rdx, %rdi

    # D_row = D + i * nl
    mov     %r9, %rsi
    imul    %r14, %rax, %rdx
    add     %rdx, %rsi

    # Compute nl_aligned = nl & ~15
    mov     %r14, %r8
    and     $~15, %r8

    # Loop over j_block (0 to nl_aligned-1 step 16)
    xor     %rcx, %rcx        # j_block = 0
.L_j_block_loop2:
    cmp     %r8, %rcx
    jge     .L_j_block_loop2_end

    # Zero 4 YMM accumulators
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    # Loop over k (0 to nj-1)
    xor     %rdx, %rdx        # k = 0
.L_k_loop2:
    cmp     %r12, %rdx
    jge     .L_k_loop2_end

    # Load t = tmp_row[k] and broadcast
    vmovsd  (%rdi, %rdx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # C_row = C + k * nl + j_block
    mov     %r11, %r8         # C
    imul    %r14, %rdx, %r9   # k * nl (r9 scratch)
    add     %r9, %r8
    add     %rcx, %r8         # C_row + j_block

    # Load 4 vectors from C
    vmovupd (%r8), %ymm8
    vmovupd 32(%r8), %ymm9
    vmovupd 64(%r8), %ymm10
    vmovupd 96(%r8), %ymm11

    # Multiply by t and accumulate
    vmulpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm0, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7

    inc     %rdx
    jmp     .L_k_loop2
.L_k_loop2_end:

    # Load D block, scale by beta, add accumulators, store
    lea     (%rsi, %rcx, 8), %r8
    vmovupd (%r8), %ymm8
    vmovupd 32(%r8), %ymm9
    vmovupd 64(%r8), %ymm10
    vmovupd 96(%r8), %ymm11

    vmulpd  %ymm3, %ymm8, %ymm8
    vmulpd  %ymm3, %ymm9, %ymm9
    vmulpd  %ymm3, %ymm10, %ymm10
    vmulpd  %ymm3, %ymm11, %ymm11

    vaddpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm6, %ymm10, %ymm10
    vaddpd  %ymm7, %ymm11, %ymm11

    vmovupd %ymm8, (%r8)
    vmovupd %ymm9, 32(%r8)
    vmovupd %ymm10, 64(%r8)
    vmovupd %ymm11, 96(%r8)

    add     $16, %rcx
    jmp     .L_j_block_loop2
.L_j_block_loop2_end:

    # Remainder loop for j (nl not multiple of 16)
    mov     %r8, %rcx         # j = nl_aligned
.L_j_remainder_loop2:
    cmp     %r14, %rcx
    jge     .L_j_remainder_end2

    # Load D[i][j], multiply by beta
    vmovsd  (%rsi, %rcx, 8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0

    # Accumulate sum_k tmp[i][k] * C[k][j]
    vxorpd  %xmm1, %xmm1, %xmm1
    xor     %r8, %r8        # k = 0
.L_k_scalar_loop2:
    cmp     %r12, %r8
    jge     .L_k_scalar_loop2_end
    vmovsd  (%rdi, %r8, 8), %xmm2          # tmp[i][k]
    mov     %r11, %r9
    imul    %r14, %r8, %r9                  # k * nl
    add     %rcx, %r9                        # + j
    vmovsd  (%r11, %r9, 8), %xmm3           # C[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    inc     %r8
    jmp     .L_k_scalar_loop2
.L_k_scalar_loop2_end:

    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi, %rcx, 8)

    inc     %rcx
    jmp     .L_j_remainder_loop2
.L_j_remainder_end2:

    inc     %rax
    jmp     .L_i_loop2
.L_i_loop2_end:

    # Clean up upper YMM state before returning
    vzeroupper

    # Epilogue
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
