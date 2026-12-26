.text
.globl mm3
.type mm3, @function

mm3:
    # ============================================================
    # Prologue: save callee-saved registers and set up stack frame
    # ============================================================
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp                  # space for 7 pointers (E,A,B,F,C,D,G)

    # Save register arguments to stack slots
    # After 6 pushes (48 bytes) + sub 56 = 104 bytes from original RSP.
    # Original stack args start at original RSP+8 (return address) + 48 (pushes) = original RSP+56.
    # But we subtracted 56 more, so they are at RSP+56+56 = RSP+112.
    mov     %r9,   (%rsp)              # E  at [rsp+0]
    mov     112(%rsp), %rax            # A  at [orig_rsp+56]
    mov     %rax,   8(%rsp)            #    -> [rsp+8]
    mov     120(%rsp), %rax            # B  at [orig_rsp+64]
    mov     %rax,  16(%rsp)            #    -> [rsp+16]
    mov     128(%rsp), %rax            # F  at [orig_rsp+72]
    mov     %rax,  24(%rsp)            #    -> [rsp+24]
    mov     136(%rsp), %rax            # C  at [orig_rsp+80]
    mov     %rax,  32(%rsp)            #    -> [rsp+32]
    mov     144(%rsp), %rax            # D  at [orig_rsp+88]
    mov     %rax,  40(%rsp)            #    -> [rsp+40]
    mov     152(%rsp), %rax            # G  at [orig_rsp+96]
    mov     %rax,  48(%rsp)            #    -> [rsp+48]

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
    jz      .Lphase1_mul               # ni >= 1 per spec, but safe

.Lzero_E_outer:
    mov     %r13, %rcx                 # nj
    mov     %rcx, %rbx
    shr     $2, %rbx                   # vec_count = nj/4
    test    %rbx, %rbx
    jz      .Lzero_E_scalar
.Lzero_E_vec:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rbx
    jnz     .Lzero_E_vec
.Lzero_E_scalar:
    mov     %r13, %rcx
    and     $3, %rcx                   # rem_count = nj%4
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
    # Register allocation for phase 1:
    #   rbx = B_base (constant)
    #   r10 = A_row_stride = nk*8
    #   r11 = E_row_stride = B_row_stride = nj*8
    #   rsi = A_row (running)
    #   rdi = B_row (running)
    #   r8  = E_row (running)
    #   rax = i counter (ni)
    #   rcx = k counter (nk)
    #   rdx = j vec counter / scalar counter
    #   r9  = free
    mov     8(%rsp), %rsi              # A base -> A_row
    mov     16(%rsp), %rbx             # B base -> B_base (save in rbx)
    mov     (%rsp),  %r8               # E base -> E_row
    mov     %r14, %r10                 # nk
    shl     $3, %r10                   # A_row_stride = nk*8
    mov     %r13, %r11                 # nj
    shl     $3, %r11                   # E_row_stride = B_row_stride = nj*8
    mov     %r12, %rax                 # ni counter
    test    %rax, %rax
    jz      .Lphase2_zero

.Lp1_i_loop:
    mov     %rbx, %rdi                 # B_row = B_base (reset each i)
    mov     %r14, %rcx                 # nk counter
    test    %rcx, %rcx
    jz      .Lp1_i_next

.Lp1_k_loop:
    # Load scalar a = A_row[k]
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0          # broadcast a to YMM0
    # Inner loop over j (vectorized)
    mov     %r13, %rdx                 # nj
    mov     %rdx, %rax
    shr     $2, %rax                   # vec_count = nj/4
    # Running pointers for this k
    mov     %rdi, %r9                  # run_B = B_row
    mov     %r8,  %r10                 # run_E = E_row (reuse r10, stride not needed inside)
    test    %rax, %rax
    jz      .Lp1_k_scalar
.Lp1_k_vec:
    vmovupd (%r9), %ymm1               # load B_vec
    vmovupd (%r10), %ymm2              # load E_vec
    vmulpd  %ymm1, %ymm0, %ymm1        # a * B_vec
    vaddpd  %ymm1, %ymm2, %ymm2        # E_vec + a*B_vec
    vmovupd %ymm2, (%r10)              # store back
    add     $32, %r9
    add     $32, %r10
    dec     %rax
    jnz     .Lp1_k_vec
.Lp1_k_scalar:
    mov     %r13, %rdx
    and     $3, %rdx                   # rem_count = nj%4
    jz      .Lp1_k_done
.Lp1_k_scalar_loop:
    vmovsd  (%r9), %xmm1               # b
    vmovsd  (%r10), %xmm2              # e
    vmulsd  %xmm1, %xmm0, %xmm1        # a * b
    vaddsd  %xmm1, %xmm2, %xmm2        # e + a*b
    vmovsd  %xmm2, (%r10)
    add     $8, %r9
    add     $8, %r10
    dec     %rdx
    jnz     .Lp1_k_scalar_loop
.Lp1_k_done:
    # Advance pointers for next k
    add     $8, %rsi                   # A_row next element (k++)
    add     %r11, %rdi                 # B_row += nj*8 (next row of B)
    dec     %rcx
    jnz     .Lp1_k_loop

.Lp1_i_next:
    add     %r10, %rsi                 # A_row += nk*8 (next row of A)
    add     %r11, %r8                  # E_row += nj*8 (next row of E)
    dec     %rax
    jnz     .Lp1_i_loop

    # ============================================================
    # Phase 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ============================================================
    # Zero F (nj rows, nl columns)
.Lphase2_zero:
    mov     24(%rsp), %rdi             # F base
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r13, %rax                 # nj
    test    %rax, %rax
    jz      .Lphase2_mul

.Lzero_F_outer:
    mov     %r15, %rcx                 # nl
    mov     %rcx, %rbx
    shr     $2, %rbx                   # vec_count = nl/4
    test    %rbx, %rbx
    jz      .Lzero_F_scalar
.Lzero_F_vec:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rbx
    jnz     .Lzero_F_vec
.Lzero_F_scalar:
    mov     %r15, %rcx
    and     $3, %rcx                   # rem_count = nl%4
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
    # Multiplication: for j in 0..nj-1, for m in 0..nm-1, for l in 0..nl-1 (vec 4)
    # Register allocation for phase 2:
    #   rbx = D_base (constant)
    #   r10 = C_row_stride = nm*8
    #   r11 = F_row_stride = D_row_stride = nl*8
    #   rsi = C_row (running)
    #   rdi = D_row (running)
    #   r8  = F_row (running)
    #   rax = j counter (nj)
    #   rcx = m counter (nm)
    #   rdx = l vec counter / scalar counter
    #   r9  = free
    mov     32(%rsp), %rsi             # C base -> C_row
    mov     40(%rsp), %rbx             # D base -> D_base (save in rbx)
    mov     24(%rsp), %r8              # F base -> F_row
    mov     %rbp, %r10                 # nm
    shl     $3, %r10                   # C_row_stride = nm*8
    mov     %r15, %r11                 # nl
    shl     $3, %r11                   # F_row_stride = D_row_stride = nl*8
    mov     %r13, %rax                 # nj counter
    test    %rax, %rax
    jz      .Lphase3_zero

.Lp2_j_loop:
    mov     %rbx, %rdi                 # D_row = D_base (reset each j)
    mov     %rbp, %rcx                 # nm counter
    test    %rcx, %rcx
    jz      .Lp2_j_next

.Lp2_m_loop:
    # Load scalar c = C_row[m]
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0          # broadcast c to YMM0
    # Inner loop over l (vectorized)
    mov     %r15, %rdx                 # nl
    mov     %rdx, %rax
    shr     $2, %rax                   # vec_count = nl/4
    # Running pointers for this m
    mov     %rdi, %r9                  # run_D = D_row
    mov     %r8,  %r10                 # run_F = F_row (reuse r10)
    test    %rax, %rax
    jz      .Lp2_m_scalar
.Lp2_m_vec:
    vmovupd (%r9), %ymm1               # load D_vec
    vmovupd (%r10), %ymm2              # load F_vec
    vmulpd  %ymm1, %ymm0, %ymm1        # c * D_vec
    vaddpd  %ymm1, %ymm2, %ymm2        # F_vec + c*D_vec
    vmovupd %ymm2, (%r10)              # store back
    add     $32, %r9
    add     $32, %r10
    dec     %rax
    jnz     .Lp2_m_vec
.Lp2_m_scalar:
    mov     %r15, %rdx
    and     $3, %rdx                   # rem_count = nl%4
    jz      .Lp2_m_done
.Lp2_m_scalar_loop:
    vmovsd  (%r9), %xmm1               # d
    vmovsd  (%r10), %xmm2              # f
    vmulsd  %xmm1, %xmm0, %xmm1        # c * d
    vaddsd  %xmm1, %xmm2, %xmm2        # f + c*d
    vmovsd  %xmm2, (%r10)
    add     $8, %r9
    add     $8, %r10
    dec     %rdx
    jnz     .Lp2_m_scalar_loop
.Lp2_m_done:
    # Advance pointers for next m
    add     $8, %rsi                   # C_row next element (m++)
    add     %r11, %rdi                 # D_row += nl*8 (next row of D)
    dec     %rcx
    jnz     .Lp2_m_loop

.Lp2_j_next:
    add     %r10, %rsi                 # C_row += nm*8 (next row of C)
    add     %r11, %r8                  # F_row += nl*8 (next row of F)
    dec     %rax
    jnz     .Lp2_j_loop

    # ============================================================
    # Phase 3: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ============================================================
    # Zero G (ni rows, nl columns)
.Lphase3_zero:
    mov     48(%rsp), %rdi             # G base
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r12, %rax                 # ni
    test    %rax, %rax
    jz      .Lphase3_mul

.Lzero_G_outer:
    mov     %r15, %rcx                 # nl
    mov     %rcx, %rbx
    shr     $2, %rbx                   # vec_count = nl/4
    test    %rbx, %rbx
    jz      .Lzero_G_scalar
.Lzero_G_vec:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rbx
    jnz     .Lzero_G_vec
.Lzero_G_scalar:
    mov     %r15, %rcx
    and     $3, %rcx                   # rem_count = nl%4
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
    # Multiplication: for i in 0..ni-1, for j in 0..nj-1, for l in 0..nl-1 (vec 4)
    # Register allocation for phase 3:
    #   rbx = F_base (constant)
    #   r10 = E_row_stride = nj*8
    #   r11 = G_row_stride = F_row_stride = nl*8
    #   rsi = E_row (running)
    #   rdi = F_row (running)
    #   r8  = G_row (running)
    #   rax = i counter (ni)
    #   rcx = j counter (nj)
    #   rdx = l vec counter / scalar counter
    #   r9  = free
    mov     (%rsp),  %rsi              # E base -> E_row
    mov     24(%rsp), %rbx             # F base -> F_base (save in rbx)
    mov     48(%rsp), %r8              # G base -> G_row
    mov     %r13, %r10                 # nj
    shl     $3, %r10                   # E_row_stride = nj*8
    mov     %r15, %r11                 # nl
    shl     $3, %r11                   # G_row_stride = F_row_stride = nl*8
    mov     %r12, %rax                 # ni counter
    test    %rax, %rax
    jz      .Ldone

.Lp3_i_loop:
    mov     %rbx, %rdi                 # F_row = F_base (reset each i)
    mov     %r13, %rcx                 # nj counter
    test    %rcx, %rcx
    jz      .Lp3_i_next

.Lp3_j_loop:
    # Load scalar e = E_row[j]
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0          # broadcast e to YMM0
    # Inner loop over l (vectorized)
    mov     %r15, %rdx                 # nl
    mov     %rdx, %rax
    shr     $2, %rax                   # vec_count = nl/4
    # Running pointers for this j
    mov     %rdi, %r9                  # run_F = F_row
    mov     %r8,  %r10                 # run_G = G_row (reuse r10)
    test    %rax, %rax
    jz      .Lp3_j_scalar
.Lp3_j_vec:
    vmovupd (%r9), %ymm1               # load F_vec
    vmovupd (%r10), %ymm2              # load G_vec
    vmulpd  %ymm1, %ymm0, %ymm1        # e * F_vec
    vaddpd  %ymm1, %ymm2, %ymm2        # G_vec + e*F_vec
    vmovupd %ymm2, (%r10)              # store back
    add     $32, %r9
    add     $32, %r10
    dec     %rax
    jnz     .Lp3_j_vec
.Lp3_j_scalar:
    mov     %r15, %rdx
    and     $3, %rdx                   # rem_count = nl%4
    jz      .Lp3_j_done
.Lp3_j_scalar_loop:
    vmovsd  (%r9), %xmm1               # f
    vmovsd  (%r10), %xmm2              # g
    vmulsd  %xmm1, %xmm0, %xmm1        # e * f
    vaddsd  %xmm1, %xmm2, %xmm2        # g + e*f
    vmovsd  %xmm2, (%r10)
    add     $8, %r9
    add     $8, %r10
    dec     %rdx
    jnz     .Lp3_j_scalar_loop
.Lp3_j_done:
    # Advance pointers for next j
    add     $8, %rsi                   # E_row next element (j++)
    add     %r11, %rdi                 # F_row += nl*8 (next row of F)
    dec     %rcx
    jnz     .Lp3_j_loop

.Lp3_i_next:
    add     %r10, %rsi                 # E_row += nj*8 (next row of E)
    add     %r11, %r8                  # G_row += nl*8 (next row of G)
    dec     %rax
    jnz     .Lp3_i_loop

.Ldone:
    # ============================================================
    # Epilogue
    # ============================================================
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm3, .-mm3
