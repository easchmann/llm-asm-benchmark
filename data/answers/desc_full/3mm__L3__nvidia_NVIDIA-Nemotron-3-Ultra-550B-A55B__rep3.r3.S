.text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and set up frame
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp                # allocate space for 12 locals (ni,nj,nk,nl,nm,E,A,B,F,C,D,G)

    # Save register arguments to local stack slots
    mov %rdi, 0(%rsp)            # ni
    mov %rsi, 8(%rsp)            # nj
    mov %rdx, 16(%rsp)           # nk
    mov %rcx, 24(%rsp)           # nl
    mov %r8,  32(%rsp)           # nm
    mov %r9,  40(%rsp)           # E

    # Load stack arguments (relative to rbp)
    mov 16(%rbp), %rax           # A
    mov %rax, 48(%rsp)
    mov 24(%rbp), %rax           # B
    mov %rax, 56(%rsp)
    mov 32(%rbp), %rax           # F
    mov %rax, 64(%rsp)
    mov 40(%rbp), %rax           # C
    mov %rax, 72(%rsp)
    mov 48(%rbp), %rax           # D
    mov %rax, 80(%rsp)
    mov 56(%rbp), %rax           # G
    mov %rax, 88(%rsp)

    # ============================================================
    # First multiplication: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # ============================================================

    # Zero E (ni x nj)
    vxorpd %ymm0, %ymm0, %ymm0
    mov 40(%rsp), %rdi           # E base
    mov 0(%rsp), %rcx            # ni
    mov 8(%rsp), %rsi            # nj
    test %rcx, %rcx
    jz 1f
.zero_E_row:
    mov %rdi, %r8
    mov %rsi, %rax
    shr $2, %rax                 # vector_count = nj/4
    test %rax, %rax
    jz .zero_E_rem
.zero_E_vec:
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %rax
    jnz .zero_E_vec
.zero_E_rem:
    mov %rsi, %rax
    and $3, %rax                 # remainder
    test %rax, %rax
    jz .zero_E_next
    vxorpd %xmm1, %xmm1, %xmm1
.zero_E_scalar:
    vmovsd %xmm1, (%r8)
    add $8, %r8
    dec %rax
    jnz .zero_E_scalar
.zero_E_next:
    lea (%rdi,%rsi,8), %rdi      # next row
    dec %rcx
    jnz .zero_E_row
1:

    # Multiply E = A * B
    # Register assignment:
    # r12 = i counter (ni)
    # r13 = nk (constant)
    # r14 = A_row_ptr
    # r15 = E_row_ptr
    # r8  = B_base
    # r9  = vector_count (nj/4)
    # r10 = remainder (nj%4)
    # r11 = A_row_stride (nk*8)
    # rax = B_row_stride (nj*8)
    # rcx = k counter
    # rdx = temporary for vector_count copy
    # rsi = B_element_ptr
    # rdi = E_element_ptr

    mov 0(%rsp), %r12            # ni
    mov 16(%rsp), %r13           # nk
    mov 48(%rsp), %r14           # A base -> A_row_ptr
    mov 40(%rsp), %r15           # E base -> E_row_ptr
    mov 56(%rsp), %r8            # B base
    mov 8(%rsp), %rax            # nj
    shl $3, %rax                 # nj*8 = B_row_stride
    mov 16(%rsp), %r11           # nk
    shl $3, %r11                 # A_row_stride = nk*8
    mov 8(%rsp), %r9             # nj
    shr $2, %r9                  # vector_count = nj/4
    mov 8(%rsp), %r10
    and $3, %r10                 # remainder = nj%4
    # rax holds B_row_stride

    test %r12, %r12
    jz .after_mult_AB
.mult_AB_i_loop:
    mov %r8, %rsi                # B_row_ptr = B_base
    mov %r13, %rcx               # k counter = nk
    test %rcx, %rcx
    jz .mult_AB_next_i
.mult_AB_k_loop:
    vmovsd (%r14), %xmm0         # load A[i][k]
    vbroadcastsd %xmm0, %ymm1    # broadcast to ymm1

    mov %rsi, %rdi               # B_element_ptr = B_row_ptr
    mov %r15, %rsi               # E_element_ptr = E_row_ptr

    mov %r9, %rdx                # vector_count copy
    test %rdx, %rdx
    jz .mult_AB_remainder
.mult_AB_vector_loop:
    vmovupd (%rdi), %ymm2        # load 4 B elements
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rsi), %ymm3        # load 4 E elements
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)        # store 4 E elements
    add $32, %rdi
    add $32, %rsi
    dec %rdx
    jnz .mult_AB_vector_loop
.mult_AB_remainder:
    mov %r10, %rdx               # remainder copy
    test %rdx, %rdx
    jz .mult_AB_end_inner
.mult_AB_scalar_loop:
    vmovsd (%rdi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rsi), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rdx
    jnz .mult_AB_scalar_loop
.mult_AB_end_inner:
    add $8, %r14                 # A_row_ptr += 8 (next k)
    add %rax, %r8                # B_row_ptr += B_row_stride (next k row)
    dec %rcx
    jnz .mult_AB_k_loop
.mult_AB_next_i:
    add %r11, %r14               # A_row_ptr += A_row_stride (next i row)
    add %rax, %r15               # E_row_ptr += B_row_stride (nj*8) (next i row)
    dec %r12
    jnz .mult_AB_i_loop
.after_mult_AB:

    # ============================================================
    # Second multiplication: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ============================================================

    # Zero F (nj x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov 64(%rsp), %rdi           # F base
    mov 8(%rsp), %rcx            # nj
    mov 24(%rsp), %rsi           # nl
    test %rcx, %rcx
    jz 2f
.zero_F_row:
    mov %rdi, %r8
    mov %rsi, %rax
    shr $2, %rax
    test %rax, %rax
    jz .zero_F_rem
.zero_F_vec:
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %rax
    jnz .zero_F_vec
.zero_F_rem:
    mov %rsi, %rax
    and $3, %rax
    test %rax, %rax
    jz .zero_F_next
    vxorpd %xmm1, %xmm1, %xmm1
.zero_F_scalar:
    vmovsd %xmm1, (%r8)
    add $8, %r8
    dec %rax
    jnz .zero_F_scalar
.zero_F_next:
    lea (%rdi,%rsi,8), %rdi
    dec %rcx
    jnz .zero_F_row
2:

    # Multiply F = C * D
    # Register assignment:
    # r12 = i counter (nj)
    # r13 = nm (constant)
    # r14 = C_row_ptr
    # r15 = F_row_ptr
    # r8  = D_base
    # r9  = vector_count (nl/4)
    # r10 = remainder (nl%4)
    # r11 = C_row_stride (nm*8)
    # rax = D_row_stride (nl*8)
    # rcx = k counter
    # rdx = temporary
    # rsi = D_element_ptr
    # rdi = F_element_ptr

    mov 8(%rsp), %r12            # nj
    mov 32(%rsp), %r13           # nm
    mov 72(%rsp), %r14           # C base -> C_row_ptr
    mov 64(%rsp), %r15           # F base -> F_row_ptr
    mov 80(%rsp), %r8            # D base
    mov 24(%rsp), %rax           # nl
    shl $3, %rax                 # nl*8 = D_row_stride
    mov 32(%rsp), %r11           # nm
    shl $3, %r11                 # C_row_stride = nm*8
    mov 24(%rsp), %r9            # nl
    shr $2, %r9                  # vector_count = nl/4
    mov 24(%rsp), %r10
    and $3, %r10                 # remainder = nl%4
    # rax holds D_row_stride

    test %r12, %r12
    jz .after_mult_CD
.mult_CD_i_loop:
    mov %r8, %rsi                # D_row_ptr = D_base
    mov %r13, %rcx               # k counter = nm
    test %rcx, %rcx
    jz .mult_CD_next_i
.mult_CD_k_loop:
    vmovsd (%r14), %xmm0
    vbroadcastsd %xmm0, %ymm1

    mov %rsi, %rdi               # D_element_ptr = D_row_ptr
    mov %r15, %rsi               # F_element_ptr = F_row_ptr

    mov %r9, %rdx
    test %rdx, %rdx
    jz .mult_CD_remainder
.mult_CD_vector_loop:
    vmovupd (%rdi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rsi), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    add $32, %rdi
    add $32, %rsi
    dec %rdx
    jnz .mult_CD_vector_loop
.mult_CD_remainder:
    mov %r10, %rdx
    test %rdx, %rdx
    jz .mult_CD_end_inner
.mult_CD_scalar_loop:
    vmovsd (%rdi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rsi), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rdx
    jnz .mult_CD_scalar_loop
.mult_CD_end_inner:
    add $8, %r14
    add %rax, %r8
    dec %rcx
    jnz .mult_CD_k_loop
.mult_CD_next_i:
    add %r11, %r14
    add %rax, %r15
    dec %r12
    jnz .mult_CD_i_loop
.after_mult_CD:

    # ============================================================
    # Third multiplication: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ============================================================

    # Zero G (ni x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov 88(%rsp), %rdi           # G base
    mov 0(%rsp), %rcx            # ni
    mov 24(%rsp), %rsi           # nl
    test %rcx, %rcx
    jz 3f
.zero_G_row:
    mov %rdi, %r8
    mov %rsi, %rax
    shr $2, %rax
    test %rax, %rax
    jz .zero_G_rem
.zero_G_vec:
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %rax
    jnz .zero_G_vec
.zero_G_rem:
    mov %rsi, %rax
    and $3, %rax
    test %rax, %rax
    jz .zero_G_next
    vxorpd %xmm1, %xmm1, %xmm1
.zero_G_scalar:
    vmovsd %xmm1, (%r8)
    add $8, %r8
    dec %rax
    jnz .zero_G_scalar
.zero_G_next:
    lea (%rdi,%rsi,8), %rdi
    dec %rcx
    jnz .zero_G_row
3:

    # Multiply G = E * F
    # Register assignment:
    # r12 = i counter (ni)
    # r13 = nj (constant)
    # r14 = E_row_ptr
    # r15 = G_row_ptr
    # r8  = F_base
    # r9  = vector_count (nl/4)
    # r10 = remainder (nl%4)
    # r11 = E_row_stride (nj*8)
    # rax = F_row_stride (nl*8)
    # rcx = k counter
    # rdx = temporary
    # rsi = F_element_ptr
    # rdi = G_element_ptr

    mov 0(%rsp), %r12            # ni
    mov 8(%rsp), %r13            # nj
    mov 40(%rsp), %r14           # E base -> E_row_ptr
    mov 88(%rsp), %r15           # G base -> G_row_ptr
    mov 64(%rsp), %r8            # F base
    mov 24(%rsp), %rax           # nl
    shl $3, %rax                 # nl*8 = F_row_stride
    mov 8(%rsp), %r11            # nj
    shl $3, %r11                 # E_row_stride = nj*8
    mov 24(%rsp), %r9            # nl
    shr $2, %r9                  # vector_count = nl/4
    mov 24(%rsp), %r10
    and $3, %r10                 # remainder = nl%4
    # rax holds F_row_stride

    test %r12, %r12
    jz .after_mult_EF
.mult_EF_i_loop:
    mov %r8, %rsi                # F_row_ptr = F_base
    mov %r13, %rcx               # k counter = nj
    test %rcx, %rcx
    jz .mult_EF_next_i
.mult_EF_k_loop:
    vmovsd (%r14), %xmm0
    vbroadcastsd %xmm0, %ymm1

    mov %rsi, %rdi               # F_element_ptr = F_row_ptr
    mov %r15, %rsi               # G_element_ptr = G_row_ptr

    mov %r9, %rdx
    test %rdx, %rdx
    jz .mult_EF_remainder
.mult_EF_vector_loop:
    vmovupd (%rdi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rsi), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    add $32, %rdi
    add $32, %rsi
    dec %rdx
    jnz .mult_EF_vector_loop
.mult_EF_remainder:
    mov %r10, %rdx
    test %rdx, %rdx
    jz .mult_EF_end_inner
.mult_EF_scalar_loop:
    vmovsd (%rdi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rsi), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rdx
    jnz .mult_EF_scalar_loop
.mult_EF_end_inner:
    add $8, %r14
    add %rax, %r8
    dec %rcx
    jnz .mult_EF_k_loop
.mult_EF_next_i:
    add %r11, %r14
    add %rax, %r15
    dec %r12
    jnz .mult_EF_i_loop
.after_mult_EF:

    # Epilogue
    add $96, %rsp                # deallocate locals
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
