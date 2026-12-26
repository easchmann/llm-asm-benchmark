.section .text
.globl mm3
.type mm3, @function
mm3:
    # Save register arguments to callee-saved registers
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # nl
    mov %r8,  %rbp          # nm
    mov %r9,  %rbx          # E_base

    # Load stack arguments into caller-saved registers
    mov 8(%rsp),  %r8       # A_base
    mov 16(%rsp), %r9       # B_base
    mov 24(%rsp), %r10      # F_base
    mov 32(%rsp), %r11      # C_base
    mov 40(%rsp), %rax      # D_base
    mov 48(%rsp), %rcx      # G_base

    # Preserve callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    ################################################################
    # 1) E = A * B   (ni x nk) * (nk x nj) -> E (ni x nj)
    ################################################################
    # Zero E (ni * nj elements)
    mov %r12, %rax          # ni
    mul %r13                # rax = ni * nj
    mov %rax, %rsi          # total elements
    test %rax, %rax
    jz .Lskip_zero_E
    mov %rax, %rdi
    shr $2, %rdi            # vector count
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.Lzero_E_vec:
    cmp %rdi, %rax
    jge .Lzero_E_vec_done
    vmovupd %ymm0, (%rbx, %rax, 32)
    inc %rax
    jmp .Lzero_E_vec
.Lzero_E_vec_done:
    shl $2, %rax            # first scalar index
.Lzero_E_scalar:
    cmp %rsi, %rax
    jge .Lskip_zero_E
    movq $0, (%rbx, %rax, 8)
    inc %rax
    jmp .Lzero_E_scalar
.Lskip_zero_E:

    # Compute nj_vec_bytes = (nj & ~3) * 8
    mov %r13, %rax
    and $~3, %rax
    shl $3, %rax            # %rax = nj_vec_bytes

    # Initialize row pointers
    mov %rbx, %rdx          # E_row = E_base
    mov %r8,  %r10          # A_row = A_base

    xor %rdi, %rdi          # i = 0
.Lloop_i_E:
    cmp %r12, %rdi
    jge .Lend_loop_i_E

    xor %rsi, %rsi          # k = 0
    mov %r9,  %r11          # B_row = B_base
.Lloop_k_E:
    cmp %r14, %rsi
    jge .Lend_loop_k_E

    # Load a = A[A_row + k] and broadcast
    vmovsd (%r10, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop over j
    xor %rcx, %rcx          # j_byte_offset = 0
.Lloop_j_vec_E:
    cmp %rax, %rcx
    jge .Lend_loop_j_vec_E

    vmovupd (%r11, %rcx), %ymm1      # B_vec
    vmovupd (%rdx, %rcx), %ymm2      # E_vec
    vfmadd213pd %ymm0, %ymm2, %ymm1  # ymm1 = a * B_vec + E_vec
    vmovupd %ymm1, (%rdx, %rcx)      # store to E

    add $32, %rcx
    jmp .Lloop_j_vec_E
.Lend_loop_j_vec_E:

    # Scalar remainder for j
    mov %r13, %r8           # nj
    and $~3, %r8            # nj_vec_elements
.Lloop_j_scalar_E:
    cmp %r13, %r8
    jge .Lend_loop_j_scalar_E
    vmovsd (%r11, %r8, 8), %xmm1     # B_scalar
    vmovsd (%rdx, %r8, 8), %xmm2     # E_scalar
    vfmadd213sd %xmm0, %xmm1, %xmm2  # xmm2 = a * B_scalar + E_scalar
    vmovsd %xmm2, (%rdx, %r8, 8)
    inc %r8
    jmp .Lloop_j_scalar_E
.Lend_loop_j_scalar_E:

    inc %rsi
    lea (%r11, %r13, 8), %r11        # B_row += nj*8
    jmp .Lloop_k_E
.Lend_loop_k_E:

    inc %rdi
    lea (%rdx, %r13, 8), %rdx        # E_row += nj*8
    lea (%r10, %r14, 8), %r10        # A_row += nk*8
    jmp .Lloop_i_E
.Lend_loop_i_E:

    ################################################################
    # 2) F = C * D   (nj x nm) * (nm x nl) -> F (nj x nl)
    ################################################################
    # Zero F (nj * nl elements)
    mov %r13, %rax          # nj
    mul %r15                # rax = nj * nl
    mov %rax, %rsi          # total elements
    test %rax, %rax
    jz .Lskip_zero_F
    mov %rax, %rdi
    shr $2, %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.Lzero_F_vec:
    cmp %rdi, %rax
    jge .Lzero_F_vec_done
    vmovupd %ymm0, (%r10, %rax, 32)
    inc %rax
    jmp .Lzero_F_vec
.Lzero_F_vec_done:
    shl $2, %rax
.Lzero_F_scalar:
    cmp %rsi, %rax
    jge .Lskip_zero_F
    movq $0, (%r10, %rax, 8)
    inc %rax
    jmp .Lzero_F_scalar
.Lskip_zero_F:

    # Compute nl_vec_bytes = (nl & ~3) * 8
    mov %r15, %r11
    and $~3, %r11
    shl $3, %r11            # %r11 = nl_vec_bytes

    # Initialize row pointers
    mov %r10, %rdx          # F_row = F_base
    mov %r11, %r8           # C_row = C_base (save C_base to r8)
    # D_base is in %rax, keep it there for initializing D_row

    xor %rdi, %rdi          # i = 0
.Lloop_i_F:
    cmp %r13, %rdi
    jge .Lend_loop_i_F

    xor %rsi, %rsi          # k = 0
    mov %rax, %r9           # D_row = D_base
.Lloop_k_F:
    cmp %rbp, %rsi
    jge .Lend_loop_k_F

    vmovsd (%r8, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %rcx, %rcx          # j_byte_offset = 0
.Lloop_j_vec_F:
    cmp %r11, %rcx
    jge .Lend_loop_j_vec_F

    vmovupd (%r9, %rcx), %ymm1       # D_vec
    vmovupd (%rdx, %rcx), %ymm2      # F_vec
    vfmadd213pd %ymm0, %ymm2, %ymm1  # ymm1 = a * D_vec + F_vec
    vmovupd %ymm1, (%rdx, %rcx)

    add $32, %rcx
    jmp .Lloop_j_vec_F
.Lend_loop_j_vec_F:

    # Scalar remainder for j
    mov %r15, %rax          # nl
    and $~3, %rax           # nl_vec_elements
.Lloop_j_scalar_F:
    cmp %r15, %rax
    jge .Lend_loop_j_scalar_F
    vmovsd (%r9, %rax, 8), %xmm1
    vmovsd (%rdx, %rax, 8), %xmm2
    vfmadd213sd %xmm0, %xmm1, %xmm2
    vmovsd %xmm2, (%rdx, %rax, 8)
    inc %rax
    jmp .Lloop_j_scalar_F
.Lend_loop_j_scalar_F:

    inc %rsi
    lea (%r9, %r15, 8), %r9          # D_row += nl*8
    jmp .Lloop_k_F
.Lend_loop_k_F:

    inc %rdi
    lea (%rdx, %r15, 8), %rdx        # F_row += nl*8
    lea (%r8, %rbp, 8), %r8          # C_row += nm*8
    jmp .Lloop_i_F
.Lend_loop_i_F:

    ################################################################
    # 3) G = E * F   (ni x nj) * (nj x nl) -> G (ni x nl)
    ################################################################
    # Zero G (ni * nl elements)
    mov %r12, %rax          # ni
    mul %r15                # rax = ni * nl
    mov %rax, %rsi          # total elements
    test %rax, %rax
    jz .Lskip_zero_G
    mov %rax, %rdi
    shr $2, %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.Lzero_G_vec:
    cmp %rdi, %rax
    jge .Lzero_G_vec_done
    vmovupd %ymm0, (%rcx, %rax, 32)
    inc %rax
    jmp .Lzero_G_vec
.Lzero_G_vec_done:
    shl $2, %rax
.Lzero_G_scalar:
    cmp %rsi, %rax
    jge .Lskip_zero_G
    movq $0, (%rcx, %rax, 8)
    inc %rax
    jmp .Lzero_G_scalar
.Lskip_zero_G:

    # Compute nl_vec_bytes = (nl & ~3) * 8
    mov %r15, %rax
    and $~3, %rax
    shl $3, %rax            # %rax = nl_vec_bytes

    # Initialize row pointers
    mov %rcx, %rdx          # G_row = G_base
    mov %rbx, %r8           # E_row = E_base
    # F_base is in %r10

    xor %rdi, %rdi          # i = 0
.Lloop_i_G:
    cmp %r12, %rdi
    jge .Lend_loop_i_G

    xor %rsi, %rsi          # k = 0
    mov %r10, %r9           # F_row = F_base
.Lloop_k_G:
    cmp %r13, %rsi
    jge .Lend_loop_k_G

    vmovsd (%r8, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %r11, %r11          # j_byte_offset = 0
.Lloop_j_vec_G:
    cmp %rax, %r11
    jge .Lend_loop_j_vec_G

    vmovupd (%r9, %r11), %ymm1       # F_vec
    vmovupd (%rdx, %r11), %ymm2      # G_vec
    vfmadd213pd %ymm0, %ymm2, %ymm1  # ymm1 = a * F_vec + G_vec
    vmovupd %ymm1, (%rdx, %r11)

    add $32, %r11
    jmp .Lloop_j_vec_G
.Lend_loop_j_vec_G:

    # Scalar remainder for j
    mov %r15, %r10          # nl
    and $~3, %r10           # nl_vec_elements
.Lloop_j_scalar_G:
    cmp %r15, %r10
    jge .Lend_loop_j_scalar_G
    vmovsd (%r9, %r10, 8), %xmm1
    vmovsd (%rdx, %r10, 8), %xmm2
    vfmadd213sd %xmm0, %xmm1, %xmm2
    vmovsd %xmm2, (%rdx, %r10, 8)
    inc %r10
    jmp .Lloop_j_scalar_G
.Lend_loop_j_scalar_G:

    inc %rsi
    lea (%r9, %r15, 8), %r9          # F_row += nl*8
    jmp .Lloop_k_G
.Lend_loop_k_G:

    inc %rdi
    lea (%rdx, %r15, 8), %rdx        # G_row += nl*8
    lea (%r8, %r13, 8), %r8          # E_row += nj*8
    jmp .Lloop_i_G
.Lend_loop_i_G:

    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
