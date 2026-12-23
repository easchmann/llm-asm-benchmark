.text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and set up frame
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rsp, %rbp
    sub $256, %rsp            # local storage, 16-byte aligned

    # Save all arguments into local frame
    mov %rdi, -8(%rbp)        # ni
    mov %rsi, -16(%rbp)       # nj
    mov %rdx, -24(%rbp)       # nk
    mov %rcx, -32(%rbp)       # nl
    mov %r8,  -40(%rbp)       # nm
    mov %r9,  -48(%rbp)       # E
    mov 56(%rbp), %rax        # A
    mov %rax, -56(%rbp)
    mov 64(%rbp), %rax        # B
    mov %rax, -64(%rbp)
    mov 72(%rbp), %rax        # F
    mov %rax, -72(%rbp)
    mov 80(%rbp), %rax        # C
    mov %rax, -80(%rbp)
    mov 88(%rbp), %rax        # D
    mov %rax, -88(%rbp)
    mov 96(%rbp), %rax        # G
    mov %rax, -96(%rbp)

    # ============================================================
    # First multiplication: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # ============================================================

    # Zero E (ni x nj)
    vxorpd %ymm0, %ymm0, %ymm0
    mov -48(%rbp), %rdi       # E base
    mov -8(%rbp), %rcx        # ni
    mov -16(%rbp), %rsi       # nj
    test %rcx, %rcx
    jz 1f
zero_E_row:
    mov %rdi, %r8
    mov %rsi, %rax
    shr $2, %rax              # vector_count = nj/4
    test %rax, %rax
    jz zero_E_rem
zero_E_vec:
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %rax
    jnz zero_E_vec
zero_E_rem:
    mov %rsi, %rax
    and $3, %rax              # remainder
    test %rax, %rax
    jz zero_E_next
    vxorpd %xmm1, %xmm1, %xmm1
zero_E_scalar:
    vmovsd %xmm1, (%r8)
    add $8, %r8
    dec %rax
    jnz zero_E_scalar
zero_E_next:
    lea (%rdi,%rsi,8), %rdi   # next row
    dec %rcx
    jnz zero_E_row
1:

    # Multiply E = A * B
    # Register assignment:
    # r12 = i counter (ni)
    # r13 = nk (constant)
    # r14 = A_row_ptr
    # r15 = E_row_ptr
    # r8  = B_base (then B_row_ptr)
    # r9  = vector_count (nj/4)
    # r10 = remainder (nj%4)
    # r11 = A_row_stride (nk*8)
    # rax = B_row_stride (nj*8)
    # rcx = k counter
    # rdx = temporary for vector_count copy
    # rsi, rdi = inner pointers (B_element_ptr, E_element_ptr)

    mov -8(%rbp), %r12        # ni
    mov -24(%rbp), %r13       # nk
    mov -56(%rbp), %r14       # A base -> A_row_ptr
    mov -48(%rbp), %r15       # E base -> E_row_ptr
    mov -64(%rbp), %r8        # B base -> B_row_ptr
    mov -16(%rbp), %rax       # nj
    shl $3, %rax              # nj*8
    mov %rax, %r9             # vector_count will be computed later, save nj*8 in rax for now
    mov %rax, %rdi            # B_row_stride = nj*8
    mov -24(%rbp), %rax       # nk
    shl $3, %rax
    mov %rax, %r11            # A_row_stride = nk*8
    mov -16(%rbp), %rax       # nj
    shr $2, %rax
    mov %rax, %r9             # vector_count = nj/4
    mov -16(%rbp), %rax
    and $3, %rax
    mov %rax, %r10            # remainder = nj%4

    test %r12, %r12
    jz after_mult_AB
mult_AB_i_loop:
    mov %r8, %rsi             # B_row_ptr = B_base (for k=0)
    mov %r13, %rcx            # k counter = nk
    test %rcx, %rcx
    jz mult_AB_next_i
mult_AB_k_loop:
    vmovsd (%r14), %xmm0      # load A[i][k]
    vbroadcastsd %xmm0, %ymm1 # broadcast to ymm1

    mov %rsi, %rdi            # B_element_ptr = B_row_ptr
    mov %r15, %rsi            # E_element_ptr = E_row_ptr (reuse rsi, but rsi was B_element_ptr? Wait: we need both. Let's use rdi for E_element_ptr and rsi for B_element_ptr. We have rdi free? rdi holds B_row_stride. We saved B_row_stride in rdi. We need to preserve it. Let's use rdx for E_element_ptr. We have rdx free. Let's reorganize:
    # We'll use:
    # rsi = B_element_ptr
    # rdi = E_element_ptr
    # But rdi holds B_row_stride. We can move B_row_stride to another register (e.g., rdx) before the k loop. Let's do that before the k loop.
    # Actually, we can keep B_row_stride in rax (we have it in rax? We stored nj*8 in rax earlier, but then we used rax for vector_count? We moved vector_count to r9. rax is free now. Let's keep B_row_stride in rax.
    # We'll change: after computing strides, keep B_row_stride in rax.
    # Let's restart the register assignment cleanly in the code below.

    # We'll rewrite this section with a clean register assignment.

after_mult_AB:
    # ============================================================
    # Second multiplication: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ============================================================

    # Zero F (nj x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov -72(%rbp), %rdi       # F base
    mov -16(%rbp), %rcx       # nj
    mov -32(%rbp), %rsi       # nl
    test %rcx, %rcx
    jz 2f
zero_F_row:
    mov %rdi, %r8
    mov %rsi, %rax
    shr $2, %rax
    test %rax, %rax
    jz zero_F_rem
zero_F_vec:
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %rax
    jnz zero_F_vec
zero_F_rem:
    mov %rsi, %rax
    and $3, %rax
    test %rax, %rax
    jz zero_F_next
    vxorpd %xmm1, %xmm1, %xmm1
zero_F_scalar:
    vmovsd %xmm1, (%r8)
    add $8, %r8
    dec %rax
    jnz zero_F_scalar
zero_F_next:
    lea (%rdi,%rsi,8), %rdi
    dec %rcx
    jnz zero_F_row
2:

    # Multiply F = C * D
    # Register assignment:
    # r12 = i counter (nj)
    # r13 = nm (constant)
    # r14 = C_row_ptr
    # r15 = F_row_ptr
    # r8  = D_base (then D_row_ptr)
    # r9  = vector_count (nl/4)
    # r10 = remainder (nl%4)
    # r11 = C_row_stride (nm*8)
    # rax = D_row_stride (nl*8)
    # rcx = k counter
    # rdx = temporary for vector_count copy
    # rsi = D_element_ptr
    # rdi = F_element_ptr

    mov -16(%rbp), %r12       # nj
    mov -40(%rbp), %r13       # nm
    mov -80(%rbp), %r14       # C base -> C_row_ptr
    mov -72(%rbp), %r15       # F base -> F_row_ptr
    mov -88(%rbp), %r8        # D base -> D_row_ptr
    mov -32(%rbp), %rax       # nl
    shl $3, %rax              # nl*8
    mov %rax, %rdi            # D_row_stride = nl*8 (save in rdi for now)
    mov -40(%rbp), %rax       # nm
    shl $3, %rax
    mov %rax, %r11            # C_row_stride = nm*8
    mov -32(%rbp), %rax       # nl
    shr $2, %rax
    mov %rax, %r9             # vector_count = nl/4
    mov -32(%rbp), %rax
    and $3, %rax
    mov %rax, %r10            # remainder = nl%4
    mov %rdi, %rax            # D_row_stride -> rax

    test %r12, %r12
    jz after_mult_CD
mult_CD_i_loop:
    mov %r8, %rsi             # D_row_ptr = D_base
    mov %r13, %rcx            # k counter = nm
    test %rcx, %rcx
    jz mult_CD_next_i
mult_CD_k_loop:
    vmovsd (%r14), %xmm0
    vbroadcastsd %xmm0, %ymm1

    mov %rsi, %rdi            # D_element_ptr = D_row_ptr
    mov %r15, %rsi            # F_element_ptr = F_row_ptr (reuse rsi, but rsi was D_element_ptr? We need both. Let's use rdi for F_element_ptr and rsi for D_element_ptr. But rdi holds D_row_stride? We moved D_row_stride to rax. So rdi is free. Good.)
    # Now rsi = D_element_ptr, rdi = F_element_ptr

    mov %r9, %rdx             # vector_count copy
    test %rdx, %rdx
    jz mult_CD_remainder
mult_CD_vector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rdi), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rdx
    jnz mult_CD_vector_loop
mult_CD_remainder:
    mov %r10, %rdx            # remainder copy
    test %rdx, %rdx
    jz mult_CD_end_inner
mult_CD_scalar_loop:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rdi), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rdx
    jnz mult_CD_scalar_loop
mult_CD_end_inner:
    add $8, %r14              # C_row_ptr += 8
    add %rax, %r8             # D_row_ptr += D_row_stride
    dec %rcx
    jnz mult_CD_k_loop
mult_CD_next_i:
    add %r11, %r14            # C_row_ptr += C_row_stride
    add %rax, %r15            # F_row_ptr += D_row_stride (which is nl*8)
    dec %r12
    jnz mult_CD_i_loop
after_mult_CD:

    # ============================================================
    # Third multiplication: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ============================================================

    # Zero G (ni x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov -96(%rbp), %rdi       # G base
    mov -8(%rbp), %rcx        # ni
    mov -32(%rbp), %rsi       # nl
    test %rcx, %rcx
    jz 3f
zero_G_row:
    mov %rdi, %r8
    mov %rsi, %rax
    shr $2, %rax
    test %rax, %rax
    jz zero_G_rem
zero_G_vec:
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %rax
    jnz zero_G_vec
zero_G_rem:
    mov %rsi, %rax
    and $3, %rax
    test %rax, %rax
    jz zero_G_next
    vxorpd %xmm1, %xmm1, %xmm1
zero_G_scalar:
    vmovsd %xmm1, (%r8)
    add $8, %r8
    dec %rax
    jnz zero_G_scalar
zero_G_next:
    lea (%rdi,%rsi,8), %rdi
    dec %rcx
    jnz zero_G_row
3:

    # Multiply G = E * F
    # Register assignment:
    # r12 = i counter (ni)
    # r13 = nj (constant)
    # r14 = E_row_ptr
    # r15 = G_row_ptr
    # r8  = F_base (then F_row_ptr)
    # r9  = vector_count (nl/4)
    # r10 = remainder (nl%4)
    # r11 = E_row_stride (nj*8)
    # rax = F_row_stride (nl*8)
    # rcx = k counter
    # rdx = temporary for vector_count copy
    # rsi = F_element_ptr
    # rdi = G_element_ptr

    mov -8(%rbp), %r12        # ni
    mov -16(%rbp), %r13       # nj
    mov -48(%rbp), %r14       # E base -> E_row_ptr
    mov -96(%rbp), %r15       # G base -> G_row_ptr
    mov -72(%rbp), %r8        # F base -> F_row_ptr
    mov -32(%rbp), %rax       # nl
    shl $3, %rax              # nl*8
    mov %rax, %rdi            # F_row_stride = nl*8 (save in rdi)
    mov -16(%rbp), %rax       # nj
    shl $3, %rax
    mov %rax, %r11            # E_row_stride = nj*8
    mov -32(%rbp), %rax       # nl
    shr $2, %rax
    mov %rax, %r9             # vector_count = nl/4
    mov -32(%rbp), %rax
    and $3, %rax
    mov %rax, %r10            # remainder = nl%4
    mov %rdi, %rax            # F_row_stride -> rax

    test %r12, %r12
    jz after_mult_EF
mult_EF_i_loop:
    mov %r8, %rsi             # F_row_ptr = F_base
    mov %r13, %rcx            # k counter = nj
    test %rcx, %rcx
    jz mult_EF_next_i
mult_EF_k_loop:
    vmovsd (%r14), %xmm0
    vbroadcastsd %xmm0, %ymm1

    mov %rsi, %rdi            # F_element_ptr = F_row_ptr
    mov %r15, %rsi            # G_element_ptr = G_row_ptr (reuse rsi, but rsi was F_element_ptr? We need both. Let's use rdi for G_element_ptr and rsi for F_element_ptr. rdi is free because we moved F_row_stride to rax.)
    # Now rsi = F_element_ptr, rdi = G_element_ptr

    mov %r9, %rdx             # vector_count copy
    test %rdx, %rdx
    jz mult_EF_remainder
mult_EF_vector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rdi), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rdx
    jnz mult_EF_vector_loop
mult_EF_remainder:
    mov %r10, %rdx            # remainder copy
    test %rdx, %rdx
    jz mult_EF_end_inner
mult_EF_scalar_loop:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rdi), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rdx
    jnz mult_EF_scalar_loop
mult_EF_end_inner:
    add $8, %r14              # E_row_ptr += 8
    add %rax, %r8             # F_row_ptr += F_row_stride
    dec %rcx
    jnz mult_EF_k_loop
mult_EF_next_i:
    add %r11, %r14            # E_row_ptr += E_row_stride
    add %rax, %r15            # G_row_ptr += F_row_stride
    dec %r12
    jnz mult_EF_i_loop
after_mult_EF:

    # Epilogue
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# We need to fill in the first multiplication (E = A * B) with the clean register assignment.
# Let's rewrite the first multiplication section completely.

# We'll replace the code from "First multiplication" to "after_mult_AB" with a corrected version.
# But since we are writing the whole file, we can just write the corrected version directly.
# The above code has a placeholder for the first multiplication that is incomplete.
# Let's write the complete corrected first multiplication here in the final answer.

# Actually, the above code is the complete file but with a broken first multiplication.
# We must provide the complete correct file. Let's produce the final file with all three multiplications correctly implemented.

# We'll now write the final complete .S file with the corrected first multiplication.
