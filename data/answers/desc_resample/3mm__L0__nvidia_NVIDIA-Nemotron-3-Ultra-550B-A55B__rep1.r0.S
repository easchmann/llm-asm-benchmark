.section .text
.globl mm3
.type mm3, @function

mm3:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to preserved registers
    mov %r9, %r10       # E
    mov %rdi, %r12      # ni
    mov %rsi, %r13      # nj
    mov %rdx, %r14      # nk
    mov %rcx, %r15      # nl
    mov %r8, %rbp       # nm

    # Load stack arguments (after 6 pushes, original stack args are at 56(%rsp) etc.)
    mov 56(%rsp), %r11  # A
    mov 64(%rsp), %rax  # B
    mov 72(%rsp), %rcx  # F
    mov 80(%rsp), %rdx  # C
    mov 88(%rsp), %rsi  # D
    mov 96(%rsp), %rdi  # G

    # ------------------------------------------------------------------
    # Part 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # ------------------------------------------------------------------
    # Save base pointers not needed in Part 1
    push %rcx           # F
    push %rdx           # C
    push %rsi           # D
    push %rdi           # G

    # Precompute strides
    mov %r13, %r8       # nj
    shl $3, %r8         # nj8 = nj * 8
    mov %r14, %r9       # nk
    shl $3, %r9         # nk8 = nk * 8

    # Initialize row pointers
    mov %r10, %rcx      # row_E = E
    mov %r11, %rdx      # row_A = A

    # i loop over ni
    xor %rbx, %rbx      # i = 0
part1_i_loop:
    cmp %r12, %rbx
    jge part1_i_done

    # Zero row_E (nj elements)
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rcx, %rsi      # ptr = row_E
    mov %r13, %rdi      # nj
    shr $2, %rdi        # nj/4
    test %rdi, %rdi
    jz part1_zero_scalar
part1_zero_vec:
    vmovupd %ymm0, (%rsi)
    add $32, %rsi
    dec %rdi
    jnz part1_zero_vec
part1_zero_scalar:
    mov %r13, %rdi
    and $3, %rdi
    jz part1_zero_done
part1_zero_scalar_loop:
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    dec %rdi
    jnz part1_zero_scalar_loop
part1_zero_done:

    # k loop over nk
    mov %rax, %rsi      # b_row = B
    xor %rdi, %rdi      # k = 0
part1_k_loop:
    cmp %r14, %rdi
    jge part1_k_done

    # Load a = row_A[k] and broadcast
    vmovsd (%rdx, %rdi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized j loop over nj
    xor %r11, %r11      # j = 0
part1_j_vec_loop:
    cmp %r13, %r11
    jge part1_j_rem

    vmovupd (%rsi, %r11, 8), %ymm1   # B[k][j:j+3]
    vmovupd (%rcx, %r11, 8), %ymm2   # E[i][j:j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx, %r11, 8)

    add $4, %r11
    jmp part1_j_vec_loop

part1_j_rem:
    # Scalar remainder
part1_j_scalar_loop:
    cmp %r13, %r11
    jge part1_j_done
    vmovsd (%rsi, %r11, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rcx, %r11, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rcx, %r11, 8)
    inc %r11
    jmp part1_j_scalar_loop
part1_j_done:

    inc %rdi
    add %r8, %rsi       # b_row += nj8
    jmp part1_k_loop
part1_k_done:

    # Next i
    inc %rbx
    add %r8, %rcx       # row_E += nj8
    mov %r14, %rsi
    shl $3, %rsi        # nk8
    add %rsi, %rdx      # row_A += nk8
    jmp part1_i_loop
part1_i_done:

    # Restore saved base pointers
    pop %rdi
    pop %rsi
    pop %rdx
    pop %rcx

    # ------------------------------------------------------------------
    # Part 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ------------------------------------------------------------------
    # Save base pointers not needed in Part 2
    push %r10           # E
    push %r11           # A
    push %rax           # B
    push %rdi           # G
    push %r12           # ni (save for later)
    push %r14           # nk (save for later)

    # Precompute strides
    mov %r15, %r11      # nl
    shl $3, %r11        # nl8
    mov %rbp, %rax      # nm
    shl $3, %rax        # nm8

    # Initialize row pointers
    mov %rcx, %r8       # row_F = F
    mov %rdx, %r9       # row_C = C

    # i loop over nj
    xor %rbx, %rbx      # i = 0
part2_i_loop:
    cmp %r13, %rbx
    jge part2_i_done

    # Zero row_F (nl elements)
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r8, %r14       # ptr = row_F
    mov %r15, %r10      # nl
    shr $2, %r10
    test %r10, %r10
    jz part2_zero_scalar
part2_zero_vec:
    vmovupd %ymm0, (%r14)
    add $32, %r14
    dec %r10
    jnz part2_zero_vec
part2_zero_scalar:
    mov %r15, %r10
    and $3, %r10
    jz part2_zero_done
part2_zero_scalar_loop:
    vmovsd %xmm0, (%r14)
    add $8, %r14
    dec %r10
    jnz part2_zero_scalar_loop
part2_zero_done:

    # k loop over nm
    mov %rsi, %r10      # d_row = D
    xor %rdi, %rdi      # k = 0
part2_k_loop:
    cmp %rbp, %rdi
    jge part2_k_done

    # Load c = row_C[k] and broadcast
    vmovsd (%r9, %rdi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized j loop over nl
    xor %r12, %r12      # j = 0
part2_j_vec_loop:
    cmp %r15, %r12
    jge part2_j_rem

    vmovupd (%r10, %r12, 8), %ymm1   # D[k][j:j+3]
    vmovupd (%r8, %r12, 8), %ymm2    # F[i][j:j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %r12, 8)

    add $4, %r12
    jmp part2_j_vec_loop

part2_j_rem:
    # Scalar remainder
part2_j_scalar_loop:
    cmp %r15, %r12
    jge part2_j_done
    vmovsd (%r10, %r12, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r8, %r12, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%r8, %r12, 8)
    inc %r12
    jmp part2_j_scalar_loop
part2_j_done:

    inc %rdi
    add %r11, %r10      # d_row += nl8
    jmp part2_k_loop
part2_k_done:

    # Next i
    inc %rbx
    add %r11, %r8       # row_F += nl8
    add %rax, %r9       # row_C += nm8
    jmp part2_i_loop
part2_i_done:

    # Restore saved registers
    pop %r14
    pop %r12
    pop %rdi
    pop %rax
    pop %r11
    pop %r10

    # ------------------------------------------------------------------
    # Part 3: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ------------------------------------------------------------------
    # Save base pointers not needed in Part 3
    push %r11           # A
    push %rax           # B
    push %rdx           # C
    push %rsi           # D

    # Precompute strides
    mov %r15, %rax      # nl
    shl $3, %rax        # nl8
    mov %r13, %rdx      # nj
    shl $3, %rdx        # nj8

    # Initialize row pointers
    mov %rdi, %r8       # row_G = G
    mov %r10, %r9       # row_E = E

    # i loop over ni
    xor %rbx, %rbx      # i = 0
part3_i_loop:
    cmp %r12, %rbx
    jge part3_i_done

    # Zero row_G (nl elements)
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r8, %r11       # ptr = row_G
    mov %r15, %r14      # nl
    shr $2, %r14
    test %r14, %r14
    jz part3_zero_scalar
part3_zero_vec:
    vmovupd %ymm0, (%r11)
    add $32, %r11
    dec %r14
    jnz part3_zero_vec
part3_zero_scalar:
    mov %r15, %r14
    and $3, %r14
    jz part3_zero_done
part3_zero_scalar_loop:
    vmovsd %xmm0, (%r11)
    add $8, %r11
    dec %r14
    jnz part3_zero_scalar_loop
part3_zero_done:

    # k loop over nj
    mov %rcx, %r11      # f_row = F
    xor %rsi, %rsi      # k = 0
part3_k_loop:
    cmp %r13, %rsi
    jge part3_k_done

    # Load e = row_E[k] and broadcast
    vmovsd (%r9, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized j loop over nl
    xor %r14, %r14      # j = 0
part3_j_vec_loop:
    cmp %r15, %r14
    jge part3_j_rem

    vmovupd (%r11, %r14, 8), %ymm1   # F[k][j:j+3]
    vmovupd (%r8, %r14, 8), %ymm2    # G[i][j:j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %r14, 8)

    add $4, %r14
    jmp part3_j_vec_loop

part3_j_rem:
    # Scalar remainder
part3_j_scalar_loop:
    cmp %r15, %r14
    jge part3_j_done
    vmovsd (%r11, %r14, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r8, %r14, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%r8, %r14, 8)
    inc %r14
    jmp part3_j_scalar_loop
part3_j_done:

    inc %rsi
    add %rax, %r11      # f_row += nl8
    jmp part3_k_loop
part3_k_done:

    # Next i
    inc %rbx
    add %rax, %r8       # row_G += nl8
    add %rdx, %r9       # row_E += nj8
    jmp part3_i_loop
part3_i_done:

    # Restore saved base pointers
    pop %rsi
    pop %rdx
    pop %rax
    pop %r11

    # Epilogue: restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
