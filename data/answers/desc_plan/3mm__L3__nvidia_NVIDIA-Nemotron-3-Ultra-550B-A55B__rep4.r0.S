.text
.globl mm3
.type mm3, @function

mm3:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp                  # space for 7 pointers (E,A,B,F,C,D,G)

    # Save register arguments to stack slots
    mov     %r9,   (%rsp)              # E
    mov     112(%rsp), %rax            # A (original stack: rsp+8 + 48 + 56 = 112)
    mov     %rax,   8(%rsp)
    mov     120(%rsp), %rax            # B
    mov     %rax,  16(%rsp)
    mov     128(%rsp), %rax            # F
    mov     %rax,  24(%rsp)
    mov     136(%rsp), %rax            # C
    mov     %rax,  32(%rsp)
    mov     144(%rsp), %rax            # D
    mov     %rax,  40(%rsp)
    mov     152(%rsp), %rax            # G
    mov     %rax,  48(%rsp)

    # Dimensions into callee-saved registers
    mov     %rdi, %r12                 # ni
    mov     %rsi, %r13                 # nj
    mov     %rdx, %r14                 # nk
    mov     %rcx, %r15                 # nl
    mov     %r8,  %rbp                 # nm

    # ============================================================
    # Phase 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # ============================================================
    # Zero E (ni rows, nj columns)
    mov     (%rsp), %rdi               # E base
    vxorpd  %ymm0, %ymm0, %ymm0        # zero vector
    mov     %r12, %rax                 # ni
    test    %rax, %rax
    jz      .Lphase1_mul               # ni >= 1 per spec, but keep safe
.Lzero_E_outer:
    mov     %r13, %rcx                 # nj
    mov     %rcx, %rbx
    shr     $2, %rbx                   # nj/4
    sal     $5, %rbx                   # vector byte stride (nj/4 * 32)
    test    %rbx, %rbx
    jz      .Lzero_E_scalar
.Lzero_E_vec:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rbx
    jnz     .Lzero_E_vec
.Lzero_E_scalar:
    mov     %r13, %rcx
    and     $3, %rcx
    jz      .Lzero_E_row_done
.Lzero_E_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lzero_E_scalar_loop
.Lzero_E_row_done:
    dec     %rax
    jnz     .Lzero_E_outer

.Lphase1_mul:
    # Multiplication: for i in 0..ni-1, for k in 0..nk-1, for j in 0..nj-1 (vec 4)
    mov     8(%rsp), %rsi              # A base
    mov     16(%rsp), %rdi             # B base
    mov     (%rsp),  %r8               # E base
    mov     %r12, %rax                 # ni
    test    %rax, %rax
    jz      .Lphase2_zero

.Lp1_i_loop:
    mov     %rsi, %r9                  # A_row = A + i*nk*8
    mov     %r8,  %r10                 # E_row = E + i*nj*8
    mov     %rdi, %r11                 # B_row = B
    mov     %r14, %rcx                 # nk
    test    %rcx, %rcx
    jz      .Lp1_i_next

.Lp1_k_loop:
    # Load scalar a = A_row[k]
    vmovsd  (%r9), %xmm0
    vbroadcastsd %xmm0, %ymm0          # broadcast a to YMM0
    # Inner loop over j (vectorized)
    mov     %r13, %rdx                 # nj
    mov     %rdx, %rbx
    shr     $2, %rbx                   # nj/4
    sal     $5, %rbx                   # vector byte count
    test    %rbx, %rbx
    jz      .Lp1_k_scalar
.Lp1_k_vec:
    vmovupd (%r11), %ymm1              # load B_vec
    vmovupd (%r10), %ymm2              # load E_vec
    vmulpd  %ymm1, %ymm0, %ymm1        # a * B_vec
    vaddpd  %ymm1, %ymm2, %ymm2        # E_vec + a*B_vec
    vmovupd %ymm2, (%r10)              # store back
    add     $32, %r11
    add     $32, %r10
    dec     %rbx
    jnz     .Lp1_k_vec
.Lp1_k_scalar:
    mov     %r13, %rdx
    and     $3, %rdx
    jz      .Lp1_k_done
.Lp1_k_scalar_loop:
    vmovsd  (%r11), %xmm1              # b
    vmovsd  (%r10), %xmm2              # e
    vmulsd  %xmm1, %xmm0, %xmm1        # a * b
    vaddsd  %xmm1, %xmm2, %xmm2        # e + a*b
    vmovsd  %xmm2, (%r10)
    add     $8, %r11
    add     $8, %r10
    dec     %rdx
    jnz     .Lp1_k_scalar_loop
.Lp1_k_done:
    # Advance pointers for next k
    lea     (%r9,%r14,8), %r9          # A_row += nk*8? Wait, A_row is per i, k loops over nk.
    # Actually A_row is fixed for this i, we just move k index. A_row[k] is at A_row + k*8.
    # We used %r9 as pointer to current k element. So add 8.
    add     $8, %r9
    # B_row moves to next row of B (nk rows, each nj columns)
    mov     %r13, %rdx
    sal     $3, %rdx                   # nj*8
    add     %rdx, %r11
    # E_row reset to start of row for next k? No, E_row accumulates across k, so stays at row start.
    # But we advanced %r10 in inner loop. Need to reset %r10 to row start for next k.
    sub     %rdx, %r10                 # E_row back to row start (nj*8 bytes)
    dec     %rcx
    jnz     .Lp1_k_loop

.Lp1_i_next:
    # Advance to next row of A and E
    mov     %r14, %rdx
    sal     $3, %rdx                   # nk*8
    add     %rdx, %rsi                 # A base for next i
    mov     %r13, %rdx
    sal     $3, %rdx                   # nj*8
    add     %rdx, %r8                  # E base for next i
    dec     %rax
    jnz     .Lp1_i_loop

    # ============================================================
    # Phase 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ============================================================
.Lphase2_zero:
    # Zero F (nj rows, nl columns)
    mov     24(%rsp), %rdi             # F base
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r13, %rax                 # nj
    test    %rax, %rax
    jz      .Lphase2_mul
.Lzero_F_outer:
    mov     %r15, %rcx                 # nl
    mov     %rcx, %rbx
    shr     $2, %rbx
    sal     $5, %rbx
    test    %rbx, %rbx
    jz      .Lzero_F_scalar
.Lzero_F_vec:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rbx
    jnz     .Lzero_F_vec
.Lzero_F_scalar:
    mov     %r15, %rcx
    and     $3, %rcx
    jz      .Lzero_F_row_done
.Lzero_F_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lzero_F_scalar_loop
.Lzero_F_row_done:
    dec     %rax
    jnz     .Lzero_F_outer

.Lphase2_mul:
    mov     32(%rsp), %rsi             # C base
    mov     40(%rsp), %rdi             # D base
    mov     24(%rsp), %r8              # F base
    mov     %r13, %rax                 # nj
    test    %rax, %rax
    jz      .Lphase3_zero

.Lp2_j_loop:
    mov     %rsi, %r9                  # C_row = C + j*nm*8
    mov     %r8,  %r10                 # F_row = F + j*nl*8
    mov     %rdi, %r11                 # D_row = D
    mov     %rbp, %rcx                 # nm
    test    %rcx, %rcx
    jz      .Lp2_j_next

.Lp2_m_loop:
    vmovsd  (%r9), %xmm0
    vbroadcastsd %xmm0, %ymm0
    mov     %r15, %rdx                 # nl
    mov     %rdx, %rbx
    shr     $2, %rbx
    sal     $5, %rbx
    test    %rbx, %rbx
    jz      .Lp2_m_scalar
.Lp2_m_vec:
    vmovupd (%r11), %ymm1              # D_vec
    vmovupd (%r10), %ymm2              # F_vec
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add     $32, %r11
    add     $32, %r10
    dec     %rbx
    jnz     .Lp2_m_vec
.Lp2_m_scalar:
    mov     %r15, %rdx
    and     $3, %rdx
    jz      .Lp2_m_done
.Lp2_m_scalar_loop:
    vmovsd  (%r11), %xmm1
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    add     $8, %r11
    add     $8, %r10
    dec     %rdx
    jnz     .Lp2_m_scalar_loop
.Lp2_m_done:
    add     $8, %r9                    # next element in C_row
    mov     %r15, %rdx
    sal     $3, %rdx                   # nl*8
    add     %rdx, %r11                 # next row of D
    sub     %rdx, %r10                 # F_row back to start
    dec     %rcx
    jnz     .Lp2_m_loop

.Lp2_j_next:
    mov     %rbp, %rdx
    sal     $3, %rdx                   # nm*8
    add     %rdx, %rsi                 # next row of C
    mov     %r15, %rdx
    sal     $3, %rdx                   # nl*8
    add     %rdx, %r8                  # next row of F
    dec     %rax
    jnz     .Lp2_j_loop

    # ============================================================
    # Phase 3: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ============================================================
.Lphase3_zero:
    # Zero G (ni rows, nl columns)
    mov     48(%rsp), %rdi             # G base
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r12, %rax                 # ni
    test    %rax, %rax
    jz      .Lphase3_mul
.Lzero_G_outer:
    mov     %r15, %rcx                 # nl
    mov     %rcx, %rbx
    shr     $2, %rbx
    sal     $5, %rbx
    test    %rbx, %rbx
    jz      .Lzero_G_scalar
.Lzero_G_vec:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rbx
    jnz     .Lzero_G_vec
.Lzero_G_scalar:
    mov     %r15, %rcx
    and     $3, %rcx
    jz      .Lzero_G_row_done
.Lzero_G_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lzero_G_scalar_loop
.Lzero_G_row_done:
    dec     %rax
    jnz     .Lzero_G_outer

.Lphase3_mul:
    mov     (%rsp),  %rsi              # E base
    mov     24(%rsp), %rdi             # F base
    mov     48(%rsp), %r8              # G base
    mov     %r12, %rax                 # ni
    test    %rax, %rax
    jz      .Ldone

.Lp3_i_loop:
    mov     %rsi, %r9                  # E_row = E + i*nj*8
    mov     %r8,  %r10                 # G_row = G + i*nl*8
    mov     %rdi, %r11                 # F_row = F
    mov     %r13, %rcx                 # nj
    test    %rcx, %rcx
    jz      .Lp3_i_next

.Lp3_j_loop:
    vmovsd  (%r9), %xmm0
    vbroadcastsd %xmm0, %ymm0
    mov     %r15, %rdx                 # nl
    mov     %rdx, %rbx
    shr     $2, %rbx
    sal     $5, %rbx
    test    %rbx, %rbx
    jz      .Lp3_j_scalar
.Lp3_j_vec:
    vmovupd (%r11), %ymm1              # F_vec
    vmovupd (%r10), %ymm2              # G_vec
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add     $32, %r11
    add     $32, %r10
    dec     %rbx
    jnz     .Lp3_j_vec
.Lp3_j_scalar:
    mov     %r15, %rdx
    and     $3, %rdx
    jz      .Lp3_j_done
.Lp3_j_scalar_loop:
    vmovsd  (%r11), %xmm1
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    add     $8, %r11
    add     $8, %r10
    dec     %rdx
    jnz     .Lp3_j_scalar_loop
.Lp3_j_done:
    add     $8, %r9                    # next element in E_row
    mov     %r15, %rdx
    sal     $3, %rdx                   # nl*8
    add     %rdx, %r11                 # next row of F
    sub     %rdx, %r10                 # G_row back to start
    dec     %rcx
    jnz     .Lp3_j_loop

.Lp3_i_next:
    mov     %r13, %rdx
    sal     $3, %rdx                   # nj*8
    add     %rdx, %rsi                 # next row of E
    mov     %r15, %rdx
    sal     $3, %rdx                   # nl*8
    add     %rdx, %r8                  # next row of G
    dec     %rax
    jnz     .Lp3_i_loop

.Ldone:
    # Epilogue
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm3, .-mm3
