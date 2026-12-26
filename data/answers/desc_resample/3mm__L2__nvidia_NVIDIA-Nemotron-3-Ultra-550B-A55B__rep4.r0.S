.global mm3
mm3:
    # Prologue: save callee-saved registers and set up frame
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r10
    push    %r11
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # allocate temporary slot for left_row

    # Save size parameters and E pointer into callee-saved registers
    mov     %rdi, %r10              # ni
    mov     %rsi, %r11              # nj
    mov     %rdx, %r12              # nk
    mov     %rcx, %r13              # nl
    mov     %r8,  %r14              # nm
    mov     %r9,  %r15              # E_base

    # Stack layout after pushes (rbp-based):
    # [rbp+72]  = A, [rbp+80]  = B, [rbp+88]  = F,
    # [rbp+96]  = C, [rbp+104] = D, [rbp+112] = G

    ################################################################
    # First multiplication: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    ################################################################
    mov     72(%rbp), %r8           # A_base
    mov     80(%rbp), %r9           # B_base (stays in r9)
    # E_base in %r15

    xor     %rax, %rax              # i = 0
.L1_i_loop:
    cmp     %r10, %rax
    jge     .L1_i_done

    mov     72(%rbp), %r8           # reload A_base (may be clobbered by remainder loop)

    # left_row = A_base + i * nk * 8
    mov     %rax, %rbx
    imul    %r12, %rbx
    lea     (%r8,%rbx,8), %rbx      # %rbx = left_row

    # output_row = E_base + i * nj * 8
    mov     %rax, %rdi
    imul    %r11, %rdi
    lea     (%r15,%rdi,8), %rdi     # %rdi = output_row

    xor     %rdx, %rdx              # j_base = 0
.L1_j_loop:
    cmp     %r11, %rdx
    jge     .L1_j_done

    # Check if at least 4 columns remain
    mov     %r11, %rsi
    sub     %rdx, %rsi
    cmp     $4, %rsi
    jl      .L1_j_remainder

    # Vectorized 4-column block
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0

    xor     %rsi, %rsi              # k = 0
    mov     %r9, %rcx               # right_row = B_base
.L1_k_loop:
    cmp     %r12, %rsi
    jge     .L1_k_done

    vmovsd  (%rbx,%rsi,8), %xmm1    # load A[i][k]
    vbroadcastsd %xmm1, %ymm1       # broadcast to 4 doubles
    vmovupd (%rcx,%rdx,8), %ymm2    # load 4 doubles from B[k][j_base..j_base+3]
    vmulpd  %ymm2, %ymm1, %ymm3     # multiply
    vaddpd  %ymm3, %ymm0, %ymm0     # accumulate

    inc     %rsi
    lea     (%rcx,%r11,8), %rcx     # right_row += nj * 8
    jmp     .L1_k_loop
.L1_k_done:

    vmovupd %ymm0, (%rdi,%rdx,8)    # store 4 doubles to E[i][j_base..j_base+3]

    add     $4, %rdx                # j_base += 4
    jmp     .L1_j_loop

.L1_j_remainder:
    # Scalar loop for remaining 1-3 columns
    mov     %rdx, %rcx              # j = j_base
.L1_rem_j_loop:
    cmp     %r11, %rcx
    jge     .L1_j_done

    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator

    xor     %rsi, %rsi              # k = 0
    mov     %r9, %r8                # right_row = B_base (reuse %r8)
.L1_rem_k_loop:
    cmp     %r12, %rsi
    jge     .L1_rem_k_done

    vmovsd  (%rbx,%rsi,8), %xmm1    # A[i][k]
    vmovsd  (%r8,%rcx,8), %xmm2     # B[k][j]
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    inc     %rsi
    lea     (%r8,%r11,8), %r8       # right_row += nj * 8
    jmp     .L1_rem_k_loop
.L1_rem_k_done:

    vmovsd  %xmm0, (%rdi,%rcx,8)    # store scalar result

    inc     %rcx
    jmp     .L1_rem_j_loop

.L1_j_done:
    inc     %rax
    jmp     .L1_i_loop
.L1_i_done:

    ################################################################
    # Second multiplication: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    ################################################################
    mov     96(%rbp), %r8           # C_base
    mov     104(%rbp), %r9          # D_base (stays in r9)
    mov     88(%rbp), %rbx          # F_base (store in rbx)

    xor     %rax, %rax              # i = 0
.L2_i_loop:
    cmp     %r11, %rax
    jge     .L2_i_done

    mov     96(%rbp), %r8           # reload C_base

    # left_row = C_base + i * nm * 8  (store in temporary stack slot)
    mov     %rax, %rcx
    imul    %r14, %rcx
    lea     (%r8,%rcx,8), %rcx
    mov     %rcx, (%rsp)            # save left_row at [rsp]

    # output_row = F_base + i * nl * 8
    mov     %rax, %rdi
    imul    %r13, %rdi
    lea     (%rbx,%rdi,8), %rdi     # %rdi = output_row

    xor     %rdx, %rdx              # j_base = 0
.L2_j_loop:
    cmp     %r13, %rdx
    jge     .L2_j_done

    mov     %r13, %rsi
    sub     %rdx, %rsi
    cmp     $4, %rsi
    jl      .L2_j_remainder

    vxorpd  %ymm0, %ymm0, %ymm0

    xor     %rsi, %rsi              # k = 0
    mov     %r9, %rcx               # right_row = D_base
.L2_k_loop:
    cmp     %r14, %rsi
    jge     .L2_k_done

    vmovsd  (%rsp,%rsi,8), %xmm1    # load C[i][k] from saved left_row
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%rcx,%rdx,8), %ymm2    # load 4 doubles from D[k][j_base..j_base+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    inc     %rsi
    lea     (%rcx,%r13,8), %rcx     # right_row += nl * 8
    jmp     .L2_k_loop
.L2_k_done:

    vmovupd %ymm0, (%rdi,%rdx,8)    # store to F[i][j_base..j_base+3]

    add     $4, %rdx
    jmp     .L2_j_loop

.L2_j_remainder:
    mov     %rdx, %rcx              # j = j_base
.L2_rem_j_loop:
    cmp     %r13, %rcx
    jge     .L2_j_done

    vxorpd  %xmm0, %xmm0, %xmm0

    xor     %rsi, %rsi              # k = 0
    mov     %r9, %r8                # right_row = D_base
.L2_rem_k_loop:
    cmp     %r14, %rsi
    jge     .L2_rem_k_done

    vmovsd  (%rsp,%rsi,8), %xmm1
    vmovsd  (%r8,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    inc     %rsi
    lea     (%r8,%r13,8), %r8
    jmp     .L2_rem_k_loop
.L2_rem_k_done:

    vmovsd  %xmm0, (%rdi,%rcx,8)

    inc     %rcx
    jmp     .L2_rem_j_loop

.L2_j_done:
    inc     %rax
    jmp     .L2_i_loop
.L2_i_done:

    ################################################################
    # Third multiplication: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    ################################################################
    mov     112(%rbp), %r9          # G_base
    # E_base in %r15, F_base in %rbx

    xor     %rax, %rax              # i = 0
.L3_i_loop:
    cmp     %r10, %rax
    jge     .L3_i_done

    # left_row = E_base + i * nj * 8  (store in temporary stack slot)
    mov     %rax, %rcx
    imul    %r11, %rcx
    lea     (%r15,%rcx,8), %rcx
    mov     %rcx, (%rsp)            # save left_row

    # output_row = G_base + i * nl * 8
    mov     %rax, %rdi
    imul    %r13, %rdi
    lea     (%r9,%rdi,8), %rdi      # %rdi = output_row

    xor     %rdx, %rdx              # j_base = 0
.L3_j_loop:
    cmp     %r13, %rdx
    jge     .L3_j_done

    mov     %r13, %rsi
    sub     %rdx, %rsi
    cmp     $4, %rsi
    jl      .L3_j_remainder

    vxorpd  %ymm0, %ymm0, %ymm0

    xor     %rsi, %rsi              # k = 0
    mov     %rbx, %rcx              # right_row = F_base
.L3_k_loop:
    cmp     %r11, %rsi
    jge     .L3_k_done

    vmovsd  (%rsp,%rsi,8), %xmm1    # load E[i][k]
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%rcx,%rdx,8), %ymm2    # load 4 doubles from F[k][j_base..j_base+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    inc     %rsi
    lea     (%rcx,%r13,8), %rcx     # right_row += nl * 8
    jmp     .L3_k_loop
.L3_k_done:

    vmovupd %ymm0, (%rdi,%rdx,8)    # store to G[i][j_base..j_base+3]

    add     $4, %rdx
    jmp     .L3_j_loop

.L3_j_remainder:
    mov     %rdx, %rcx              # j = j_base
.L3_rem_j_loop:
    cmp     %r13, %rcx
    jge     .L3_j_done

    vxorpd  %xmm0, %xmm0, %xmm0

    xor     %rsi, %rsi              # k = 0
    mov     %rbx, %r8               # right_row = F_base
.L3_rem_k_loop:
    cmp     %r11, %rsi
    jge     .L3_rem_k_done

    vmovsd  (%rsp,%rsi,8), %xmm1
    vmovsd  (%r8,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    inc     %rsi
    lea     (%r8,%r13,8), %r8
    jmp     .L3_rem_k_loop
.L3_rem_k_done:

    vmovsd  %xmm0, (%rdi,%rcx,8)

    inc     %rcx
    jmp     .L3_rem_j_loop

.L3_j_done:
    inc     %rax
    jmp     .L3_i_loop
.L3_i_done:

    # Epilogue
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %r11
    pop     %r10
    pop     %rbx
    pop     %rbp
    ret
