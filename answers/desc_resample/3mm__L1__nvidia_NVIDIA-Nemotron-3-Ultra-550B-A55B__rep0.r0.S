.section .text
.globl mm3
.type mm3, @function

mm3:
    # Prologue: save callee-saved registers and set up stack frame
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # align stack to 16 bytes
    mov %rsp, %rbp          # frame pointer
    sub $64, %rsp           # allocate space for saved pointers

    # ------------------------------------------------------------
    # Arguments (System V AMD64):
    #   RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm, R9 = E
    #   Stack: A, B, F, C, D, G
    # ------------------------------------------------------------
    # Move dimensions to callee-saved registers
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # nl
    mov %r8,  %rbx          # nm

    # Save E pointer (R9) to a caller-saved register
    mov %r9, %r10           # E_base

    # Load the six pointer arguments from the stack
    # After the 6 pushes + 8 byte alignment, original stack args are at:
    #   RBP + 64 = A, +72 = B, +80 = F, +88 = C, +96 = D, +104 = G
    mov 64(%rbp), %rdi      # A
    mov 72(%rbp), %rsi      # B
    mov 80(%rbp), %rdx      # F
    mov 88(%rbp), %rcx      # C
    mov 96(%rbp), %r8       # D
    mov 104(%rbp), %r9      # G

    # Save pointers not needed for the first multiplication
    mov %rdx, -8(%rbp)      # F_base
    mov %rcx, -16(%rbp)     # C_base
    mov %r8,  -24(%rbp)     # D_base
    mov %r9,  -32(%rbp)     # G_base

    # ============================================================
    # Zero matrices E, F, G
    # ============================================================

    # --- Zero E (ni x nj) --------------------------------------
    # R10 = E_base, R12 = ni, R13 = nj
    mov %r10, %rcx          # row pointer
    xor %rax, %rax          # i = 0
    mov %r13, %r11
    shl $3, %r11            # stride_E = nj * 8
    vxorpd %xmm0, %xmm0, %xmm0
zero_E_outer:
    xor %r9, %r9            # j = 0
zero_E_inner:
    cmp %r13, %r9
    jge zero_E_next_row
    vmovsd %xmm0, (%rcx, %r9, 8)
    inc %r9
    jmp zero_E_inner
zero_E_next_row:
    inc %rax
    add %r11, %rcx
    cmp %r12, %rax
    jl zero_E_outer

    # --- Zero F (nj x nl) --------------------------------------
    mov -8(%rbp), %rcx      # F_base
    xor %rax, %rax          # i = 0
    mov %r15, %r11
    shl $3, %r11            # stride_F = nl * 8
    vxorpd %xmm0, %xmm0, %xmm0
zero_F_outer:
    xor %r9, %r9            # j = 0
zero_F_inner:
    cmp %r15, %r9
    jge zero_F_next_row
    vmovsd %xmm0, (%rcx, %r9, 8)
    inc %r9
    jmp zero_F_inner
zero_F_next_row:
    inc %rax
    add %r11, %rcx
    cmp %r13, %rax          # rows = nj
    jl zero_F_outer

    # --- Zero G (ni x nl) --------------------------------------
    mov -32(%rbp), %rcx     # G_base
    xor %rax, %rax          # i = 0
    mov %r15, %r11
    shl $3, %r11            # stride_G = nl * 8
    vxorpd %xmm0, %xmm0, %xmm0
zero_G_outer:
    xor %r9, %r9            # j = 0
zero_G_inner:
    cmp %r15, %r9
    jge zero_G_next_row
    vmovsd %xmm0, (%rcx, %r9, 8)
    inc %r9
    jmp zero_G_inner
zero_G_next_row:
    inc %rax
    add %r11, %rcx
    cmp %r12, %rax          # rows = ni
    jl zero_G_outer

    # ============================================================
    # E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # A in RDI, B in RSI, E in R10
    # Dimensions: ni=R12, nj=R13, nk=R14
    # ============================================================
    mov %rdi, %rdx          # A_row_ptr = A_base
    mov %rsi, %r11          # save B_base in R11
    mov %r10, %rcx          # E_row_ptr = E_base
    mov %r14, %rdi
    shl $3, %rdi            # stride_A = nk * 8
    mov %r13, %r8
    shl $3, %r8             # stride_B = nj * 8
    xor %rax, %rax          # i = 0

mult_AB_outer_i:
    mov %r11, %rsi          # B_row_ptr = B_base
    xor %r9, %r9            # k = 0
mult_AB_outer_k:
    vmovsd (%rdx, %r9, 8), %xmm0   # a = A[i][k]
    xor %r10, %r10                 # j = 0
mult_AB_inner_j:
    cmp %r13, %r10
    jge mult_AB_end_j
    vmovsd (%rsi, %r10, 8), %xmm1  # b = B[k][j]
    vmulsd %xmm0, %xmm1, %xmm1     # a * b
    vmovsd (%rcx, %r10, 8), %xmm2  # e = E[i][j]
    vaddsd %xmm1, %xmm2, %xmm2     # e += a*b
    vmovsd %xmm2, (%rcx, %r10, 8)  # store
    inc %r10
    jmp mult_AB_inner_j
mult_AB_end_j:
    inc %r9
    add %r8, %rsi                  # next row of B
    cmp %r14, %r9
    jl mult_AB_outer_k
    add %rdi, %rdx                 # next row of A
    add %r8, %rcx                  # next row of E
    inc %rax
    cmp %r12, %rax
    jl mult_AB_outer_i

    # ============================================================
    # F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # C from -16(%rbp), D from -24(%rbp), F from -8(%rbp)
    # Dimensions: rows=nj=R13, inner=nm=RBX, cols=nl=R15
    # ============================================================
    mov -16(%rbp), %rdi     # C_base
    mov -24(%rbp), %rsi     # D_base
    mov -8(%rbp),  %r10     # F_base
    mov %r10, %r11          # save D_base in R11
    mov %rdi, %rdx          # C_row_ptr
    mov %r10, %rcx          # F_row_ptr
    mov %rbx, %rdi
    shl $3, %rdi            # stride_C = nm * 8
    mov %r15, %r8
    shl $3, %r8             # stride_D = nl * 8
    xor %rax, %rax          # i = 0

mult_CD_outer_i:
    mov %r11, %rsi          # D_row_ptr = D_base
    xor %r9, %r9            # k = 0
mult_CD_outer_k:
    vmovsd (%rdx, %r9, 8), %xmm0   # c = C[i][k]
    xor %r10, %r10                 # j = 0
mult_CD_inner_j:
    cmp %r15, %r10
    jge mult_CD_end_j
    vmovsd (%rsi, %r10, 8), %xmm1  # d = D[k][j]
    vmulsd %xmm0, %xmm1, %xmm1     # c * d
    vmovsd (%rcx, %r10, 8), %xmm2  # f = F[i][j]
    vaddsd %xmm1, %xmm2, %xmm2     # f += c*d
    vmovsd %xmm2, (%rcx, %r10, 8)  # store
    inc %r10
    jmp mult_CD_inner_j
mult_CD_end_j:
    inc %r9
    add %r8, %rsi                  # next row of D
    cmp %rbx, %r9
    jl mult_CD_outer_k
    add %rdi, %rdx                 # next row of C
    add %r8, %rcx                  # next row of F
    inc %rax
    cmp %r13, %rax                 # rows = nj
    jl mult_CD_outer_i

    # ============================================================
    # G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # E in R10, F from -8(%rbp), G from -32(%rbp)
    # Dimensions: rows=ni=R12, inner=nj=R13, cols=nl=R15
    # ============================================================
    mov %r10, %r11          # save E_base
    mov -8(%rbp), %rsi      # F_base
    mov -32(%rbp), %rcx     # G_base
    mov %rsi, %r10          # save F_base in R10
    mov %r11, %rdx          # E_row_ptr
    mov %rcx, %rcx          # G_row_ptr
    mov %r13, %rdi
    shl $3, %rdi            # stride_E = nj * 8
    mov %r15, %r8
    shl $3, %r8             # stride_F = nl * 8
    xor %rax, %rax          # i = 0

mult_EF_outer_i:
    mov %r10, %rsi          # F_row_ptr = F_base
    xor %r9, %r9            # k = 0
mult_EF_outer_k:
    vmovsd (%rdx, %r9, 8), %xmm0   # e = E[i][k]
    xor %r11, %r11                 # j = 0
mult_EF_inner_j:
    cmp %r15, %r11
    jge mult_EF_end_j
    vmovsd (%rsi, %r11, 8), %xmm1  # f = F[k][j]
    vmulsd %xmm0, %xmm1, %xmm1     # e * f
    vmovsd (%rcx, %r11, 8), %xmm2  # g = G[i][j]
    vaddsd %xmm1, %xmm2, %xmm2     # g += e*f
    vmovsd %xmm2, (%rcx, %r11, 8)  # store
    inc %r11
    jmp mult_EF_inner_j
mult_EF_end_j:
    inc %r9
    add %r8, %rsi                  # next row of F
    cmp %r13, %r9
    jl mult_EF_outer_k
    add %rdi, %rdx                 # next row of E
    add %r8, %rcx                  # next row of G
    inc %rax
    cmp %r12, %rax                 # rows = ni
    jl mult_EF_outer_i

    # ============================================================
    # Epilogue
    # ============================================================
    mov %rbp, %rsp
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
