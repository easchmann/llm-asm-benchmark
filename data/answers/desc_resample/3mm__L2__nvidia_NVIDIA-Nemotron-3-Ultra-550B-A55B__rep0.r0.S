.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move integer arguments to saved registers
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm, R9=E
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8,  %rbx        # nm
    # R9 already holds E

    # Load A and B from stack (after 5 pushes, stack offsets:)
    # 0(%rsp)=rbx, 8=%r12, 16=%r13, 24=%r14, 32=%r15, 40=ret, 48=A, 56=B, 64=F, 72=C, 80=D, 88=G
    movq    48(%rsp), %r10    # A
    movq    56(%rsp), %r11    # B

    # ------------------------------------------------------------
    # First multiplication: E = A * B
    # A (ni x nk), B (nk x nj), E (ni x nj)
    # Registers:
    #   R12 = ni, R13 = nj, R14 = nk
    #   R10 = A_ptr (current element in A)
    #   R9  = E_ptr (current row of E)
    #   R11 = B_base
    #   RAX = i, RCX = k, R8 = B_row_ptr
    #   RSI, RDI, RDX = temporaries
    # ------------------------------------------------------------
    xorq    %rax, %rax                # i = 0
.L_i_loop1:
    cmpq    %r12, %rax
    jge     .L_i_loop1_end

    # Zero current row of E (length nj)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r9, %rsi                 # temp pointer for zeroing
    movq    %r13, %rdx
    shrq    $2, %rdx                  # vector count
    jz      .L_zero_scalar1
.L_zero_vec1:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rdx
    jnz     .L_zero_vec1
.L_zero_scalar1:
    movq    %r13, %rdx
    andq    $3, %rdx
    jz      .L_zero_done1
    movq    %r13, %rsi
    andq    $-4, %rsi                 # nj_vec
.L_zero_rem1:
    cmpq    %r13, %rsi
    jge     .L_zero_done1
    vmovsd  %xmm0, (%r9, %rsi, 8)
    incq    %rsi
    jmp     .L_zero_rem1
.L_zero_done1:

    # k loop
    xorq    %rcx, %rcx                # k = 0
    movq    %r11, %r8                 # B_row_ptr = B_base
.L_k_loop1:
    cmpq    %r14, %rcx
    jge     .L_k_loop1_end

    # Load a = A[i][k]
    vmovsd  (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized j loop
    movq    %r9, %rsi                 # E_vec_ptr
    movq    %r8, %rdi                 # B_vec_ptr
    movq    %r13, %rdx
    shrq    $2, %rdx
    jz      .L_vec_scalar1
.L_vec_loop1:
    vmovupd (%rdi), %ymm2             # load 4 B elements
    vmovupd (%rsi), %ymm3             # load 4 E elements
    vmulpd  %ymm1, %ymm2, %ymm2       # a * B
    vaddpd  %ymm2, %ymm3, %ymm3       # E + a*B
    vmovupd %ymm3, (%rsi)             # store back to E
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rdx
    jnz     .L_vec_loop1
.L_vec_scalar1:
    # Remainder loop
    movq    %r13, %rdx
    andq    $3, %rdx
    jz      .L_vec_done1
    movq    %r13, %rsi
    andq    $-4, %rsi                 # nj_vec
.L_rem_loop1:
    cmpq    %r13, %rsi
    jge     .L_vec_done1
    vmovsd  (%r8, %rsi, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r9, %rsi, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9, %rsi, 8)
    incq    %rsi
    jmp     .L_rem_loop1
.L_vec_done1:

    # Advance pointers for next k
    addq    $8, %r10                  # A_ptr += 8
    movq    %r13, %rsi
    shlq    $3, %rsi                  # nj * 8
    addq    %rsi, %r8                 # B_row_ptr += nj*8
    incq    %rcx
    jmp     .L_k_loop1
.L_k_loop1_end:

    # Advance E_ptr to next row (nj * 8)
    movq    %r13, %rsi
    shlq    $3, %rsi
    addq    %rsi, %r9

    incq    %rax
    jmp     .L_i_loop1
.L_i_loop1_end:

    # ------------------------------------------------------------
    # Second multiplication: F = C * D
    # C (nj x nm), D (nm x nl), F (nj x nl)
    # Load C, D, F from stack
    # ------------------------------------------------------------
    movq    72(%rsp), %r10            # C
    movq    80(%rsp), %r11            # D
    movq    64(%rsp), %r8             # F

    # Registers:
    #   R13 = nj, RBX = nm, R15 = nl
    #   R10 = C_ptr (current row of C)
    #   R8  = F_ptr (current row of F)
    #   R11 = D_base
    #   RAX = j, RCX = m, RSI = D_row_ptr, RDI = F_vec_ptr, RDX = D_vec_ptr
    xorq    %rax, %rax                # j = 0
.L_j_loop2:
    cmpq    %r13, %rax
    jge     .L_j_loop2_end

    # Zero current row of F (length nl)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8, %rsi
    movq    %r15, %rdx
    shrq    $2, %rdx
    jz      .L_zero_scalar2
.L_zero_vec2:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rdx
    jnz     .L_zero_vec2
.L_zero_scalar2:
    movq    %r15, %rdx
    andq    $3, %rdx
    jz      .L_zero_done2
    movq    %r15, %rsi
    andq    $-4, %rsi
.L_zero_rem2:
    cmpq    %r15, %rsi
    jge     .L_zero_done2
    vmovsd  %xmm0, (%r8, %rsi, 8)
    incq    %rsi
    jmp     .L_zero_rem2
.L_zero_done2:

    # m loop
    xorq    %rcx, %rcx                # m = 0
    movq    %r11, %rsi                # D_row_ptr = D_base
.L_m_loop2:
    cmpq    %rbx, %rcx
    jge     .L_m_loop2_end

    # Load c = C[j][m]
    vmovsd  (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized l loop
    movq    %r8, %rdi                 # F_vec_ptr
    movq    %rsi, %rdx                # D_vec_ptr
    movq    %r15, %rcx                # nl (reuse RCX for vector count, save m in RAX? but RAX is j)
    # We need to save m counter. Use R12 (ni) as temporary? But ni not used here. We can use R12.
    # Actually we have RBX=nm, R13=nj, R14=nk, R15=nl, R12=ni. We can use R12 for m counter.
    # Let's reorganize: use R12 for m counter, keep RCX for vector count.
    # We'll adjust: before m loop, move m counter to R12.
    # But for simplicity, we can just use a different register for vector count.
    # We have RDX free? We used RDX for D_vec_ptr. We can use RCX for vector count and save m in R12.
    # Let's do:
    #   movq %rcx, %r12   # save m
    #   movq %r15, %rcx   # nl
    #   shrq $2, %rcx
    #   ...
    #   after vector loop, restore m from %r12 to %rcx.
    # This is fine.
    movq    %rcx, %r12                # save m
    movq    %r15, %rcx
    shrq    $2, %rcx
    jz      .L_vec_scalar2
.L_vec_loop2:
    vmovupd (%rdx), %ymm2
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %rcx
    jnz     .L_vec_loop2
.L_vec_scalar2:
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      .L_vec_done2
    movq    %r15, %rdx
    andq    $-4, %rdx
.L_rem_loop2:
    cmpq    %r15, %rdx
    jge     .L_vec_done2
    vmovsd  (%rsi, %rdx, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8, %rdx, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %rdx, 8)
    incq    %rdx
    jmp     .L_rem_loop2
.L_vec_done2:
    movq    %r12, %rcx                # restore m

    # Advance pointers for next m
    addq    $8, %r10                  # C_ptr += 8
    movq    %r15, %rdx
    shlq    $3, %rdx                  # nl * 8
    addq    %rdx, %rsi                # D_row_ptr += nl*8
    incq    %rcx
    jmp     .L_m_loop2
.L_m_loop2_end:

    # Advance F_ptr to next row (nl * 8)
    movq    %r15, %rdx
    shlq    $3, %rdx
    addq    %rdx, %r8

    incq    %rax
    jmp     .L_j_loop2
.L_j_loop2_end:

    # ------------------------------------------------------------
    # Third multiplication: G = E * F
    # E (ni x nj), F (nj x nl), G (ni x nl)
    # E in R9, F in R8, load G from stack
    # ------------------------------------------------------------
    movq    88(%rsp), %r10            # G

    # Registers:
    #   R12 = ni, R13 = nj, R15 = nl
    #   R9  = E_ptr (current row of E)
    #   R8  = F_base (constant)
    #   R10 = G_ptr (current row of G)
    #   RAX = i, RCX = j, RSI = F_row_ptr, RDI = G_vec_ptr, RDX = F_vec_ptr
    xorq    %rax, %rax                # i = 0
.L_i_loop3:
    cmpq    %r12, %rax
    jge     .L_i_loop3_end

    # Zero current row of G (length nl)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rsi
    movq    %r15, %rdx
    shrq    $2, %rdx
    jz      .L_zero_scalar3
.L_zero_vec3:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rdx
    jnz     .L_zero_vec3
.L_zero_scalar3:
    movq    %r15, %rdx
    andq    $3, %rdx
    jz      .L_zero_done3
    movq    %r15, %rsi
    andq    $-4, %rsi
.L_zero_rem3:
    cmpq    %r15, %rsi
    jge     .L_zero_done3
    vmovsd  %xmm0, (%r10, %rsi, 8)
    incq    %rsi
    jmp     .L_zero_rem3
.L_zero_done3:

    # j loop
    xorq    %rcx, %rcx                # j = 0
    movq    %r8, %rsi                 # F_row_ptr = F_base
.L_j_loop3:
    cmpq    %r13, %rcx
    jge     .L_j_loop3_end

    # Load e = E[i][j]
    vmovsd  (%r9), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized l loop
    movq    %r10, %rdi                # G_vec_ptr
    movq    %rsi, %rdx                # F_vec_ptr
    movq    %rcx, %r11                # save j (R11 free now)
    movq    %r15, %rcx
    shrq    $2, %rcx
    jz      .L_vec_scalar3
.L_vec_loop3:
    vmovupd (%rdx), %ymm2
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %rcx
    jnz     .L_vec_loop3
.L_vec_scalar3:
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      .L_vec_done3
    movq    %r15, %rdx
    andq    $-4, %rdx
.L_rem_loop3:
    cmpq    %r15, %rdx
    jge     .L_vec_done3
    vmovsd  (%rsi, %rdx, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10, %rdx, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10, %rdx, 8)
    incq    %rdx
    jmp     .L_rem_loop3
.L_vec_done3:
    movq    %r11, %rcx                # restore j

    # Advance pointers for next j
    addq    $8, %r9                   # E_ptr += 8
    movq    %r15, %rdx
    shlq    $3, %rdx                  # nl * 8
    addq    %rdx, %rsi                # F_row_ptr += nl*8
    incq    %rcx
    jmp     .L_j_loop3
.L_j_loop3_end:

    # Advance G_ptr to next row (nl * 8)
    movq    %r15, %rdx
    shlq    $3, %rdx
    addq    %rdx, %r10

    incq    %rax
    jmp     .L_i_loop3
.L_i_loop3_end:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size mm3, .-mm3
