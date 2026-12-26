.section .text
.globl mm3
.type mm3, @function
mm3:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %rbx, -48
    .cfi_offset %rbp, -40
    .cfi_offset %r12, -32
    .cfi_offset %r13, -24
    .cfi_offset %r14, -16
    .cfi_offset %r15, -8

    # Move arguments to callee-saved registers
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    mov %rdi, %r12    # ni
    mov %rsi, %r13    # nj
    mov %rdx, %r14    # nk
    mov %rcx, %r15    # nl
    mov %r8,  %rbx    # nm
    mov %r9,  %rbp    # E (also used as scratch)

    # ============================================================
    # First matmul: E = A * B   (ni x nj = ni x nk * nk x nj)
    # ============================================================
    # Stack offsets after 6 pushes: A=56, B=64, F=72, C=80, D=88, G=96
    mov 56(%rsp), %r11        # A_base -> left_row_ptr
    mov %rbp, %r10            # E_base -> output_row_ptr

    mov %r13, %r8             # nj
    sal $3, %r8               # r8 = stride_E = stride_B = nj*8
    mov %r14, %r9
    sal $3, %r9               # r9 = stride_A = nk*8

    vxorpd %ymm0, %ymm0, %ymm0    # zero vector

    xor %rdi, %rdi            # i = 0
.Lmm1_i_loop:
    cmp %rdi, %r12
    jge .Lmm1_i_done

    # Zero output row (r10)
    mov %r13, %rax
    and $~3, %rax             # rax = vector limit (N & ~3)
    xor %rcx, %rcx            # j = 0
.Lmm1_zero_vec:
    cmp %rcx, %rax
    jge .Lmm1_zero_scalar
    vmovupd %ymm0, (%r10, %rcx, 8)
    add $4, %rcx
    jmp .Lmm1_zero_vec
.Lmm1_zero_scalar:
    cmp %rcx, %r13
    jge .Lmm1_zero_done
    vmovsd %xmm0, (%r10, %rcx, 8)
    inc %rcx
    jmp .Lmm1_zero_scalar
.Lmm1_zero_done:

    # Load B_base and initialize right_row_ptr
    mov 64(%rsp), %rdx        # B_base
    mov %rdx, %rax            # right_row_ptr = B_base
    mov %r13, %rdx
    and $~3, %rdx             # rdx = vector limit for j loop

    xor %rsi, %rsi            # k = 0
.Lmm1_k_loop:
    cmp %rsi, %r14
    jge .Lmm1_k_done

    # Broadcast A[i,k]
    lea (%r11, %rsi, 8), %rcx
    vbroadcastsd (%rcx), %ymm0

    xor %rcx, %rcx            # j = 0
.Lmm1_j_vec_loop:
    cmp %rcx, %rdx
    jge .Lmm1_j_scalar_loop
    vmovupd (%rax, %rcx, 8), %ymm1      # load B[k, j:j+4]
    vmovupd (%r10, %rcx, 8), %ymm2      # load E[i, j:j+4]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %rcx, 8)      # store E[i, j:j+4]
    add $4, %rcx
    jmp .Lmm1_j_vec_loop

.Lmm1_j_scalar_loop:
    cmp %rcx, %r13
    jge .Lmm1_j_done
    vmovsd (%rax, %rcx, 8), %xmm1
    vmovsd (%r10, %rcx, 8), %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10, %rcx, 8)
    inc %rcx
    jmp .Lmm1_j_scalar_loop

.Lmm1_j_done:
    inc %rsi
    add %r8, %rax            # right_row_ptr += stride_B
    jmp .Lmm1_k_loop

.Lmm1_k_done:
    add %r9, %r11            # left_row_ptr += stride_A
    add %r8, %r10            # output_row_ptr += stride_E
    inc %rdi
    jmp .Lmm1_i_loop

.Lmm1_i_done:


    # ============================================================
    # Second matmul: F = C * D   (nj x nl = nj x nm * nm x nl)
    # ============================================================
    mov 72(%rsp), %r10        # F_base -> output_row_ptr
    mov 80(%rsp), %r11        # C_base -> left_row_ptr
    # D_base loaded inside i-loop from 88(%rsp)

    mov %r15, %r8             # nl
    sal $3, %r8               # r8 = stride_F = stride_D = nl*8
    mov %rbx, %r9
    sal $3, %r9               # r9 = stride_C = nm*8

    vxorpd %ymm0, %ymm0, %ymm0

    xor %rdi, %rdi            # i = 0
.Lmm2_i_loop:
    cmp %rdi, %r13            # M = nj
    jge .Lmm2_i_done

    # Zero output row
    mov %r15, %rax
    and $~3, %rax
    xor %rcx, %rcx
.Lmm2_zero_vec:
    cmp %rcx, %rax
    jge .Lmm2_zero_scalar
    vmovupd %ymm0, (%r10, %rcx, 8)
    add $4, %rcx
    jmp .Lmm2_zero_vec
.Lmm2_zero_scalar:
    cmp %rcx, %r15
    jge .Lmm2_zero_done
    vmovsd %xmm0, (%r10, %rcx, 8)
    inc %rcx
    jmp .Lmm2_zero_scalar
.Lmm2_zero_done:

    mov 88(%rsp), %rdx        # D_base
    mov %rdx, %rax            # right_row_ptr = D_base
    mov %r15, %rdx
    and $~3, %rdx             # vector limit

    xor %rsi, %rsi            # k = 0
.Lmm2_k_loop:
    cmp %rsi, %rbx            # K = nm
    jge .Lmm2_k_done

    lea (%r11, %rsi, 8), %rcx
    vbroadcastsd (%rcx), %ymm0

    xor %rcx, %rcx
.Lmm2_j_vec_loop:
    cmp %rcx, %rdx
    jge .Lmm2_j_scalar_loop
    vmovupd (%rax, %rcx, 8), %ymm1
    vmovupd (%r10, %rcx, 8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %rcx, 8)
    add $4, %rcx
    jmp .Lmm2_j_vec_loop

.Lmm2_j_scalar_loop:
    cmp %rcx, %r15
    jge .Lmm2_j_done
    vmovsd (%rax, %rcx, 8), %xmm1
    vmovsd (%r10, %rcx, 8), %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10, %rcx, 8)
    inc %rcx
    jmp .Lmm2_j_scalar_loop

.Lmm2_j_done:
    inc %rsi
    add %r8, %rax
    jmp .Lmm2_k_loop

.Lmm2_k_done:
    add %r9, %r11
    add %r8, %r10
    inc %rdi
    jmp .Lmm2_i_loop

.Lmm2_i_done:


    # ============================================================
    # Third matmul: G = E * F   (ni x nl = ni x nj * nj x nl)
    # ============================================================
    mov 96(%rsp), %r10        # G_base -> output_row_ptr
    mov %rbp, %r11            # E_base -> left_row_ptr
    # F_base loaded inside i-loop from 72(%rsp)

    mov %r15, %r8             # nl
    sal $3, %r8               # r8 = stride_G = stride_F = nl*8
    mov %r13, %r9
    sal $3, %r9               # r9 = stride_E = nj*8

    vxorpd %ymm0, %ymm0, %ymm0

    xor %rdi, %rdi            # i = 0
.Lmm3_i_loop:
    cmp %rdi, %r12            # M = ni
    jge .Lmm3_i_done

    # Zero output row
    mov %r15, %rax
    and $~3, %rax
    xor %rcx, %rcx
.Lmm3_zero_vec:
    cmp %rcx, %rax
    jge .Lmm3_zero_scalar
    vmovupd %ymm0, (%r10, %rcx, 8)
    add $4, %rcx
    jmp .Lmm3_zero_vec
.Lmm3_zero_scalar:
    cmp %rcx, %r15
    jge .Lmm3_zero_done
    vmovsd %xmm0, (%r10, %rcx, 8)
    inc %rcx
    jmp .Lmm3_zero_scalar
.Lmm3_zero_done:

    mov 72(%rsp), %rdx        # F_base
    mov %rdx, %rax            # right_row_ptr = F_base
    mov %r15, %rdx
    and $~3, %rdx             # vector limit

    xor %rsi, %rsi            # k = 0
.Lmm3_k_loop:
    cmp %rsi, %r13            # K = nj
    jge .Lmm3_k_done

    lea (%r11, %rsi, 8), %rcx
    vbroadcastsd (%rcx), %ymm0

    xor %rcx, %rcx
.Lmm3_j_vec_loop:
    cmp %rcx, %rdx
    jge .Lmm3_j_scalar_loop
    vmovupd (%rax, %rcx, 8), %ymm1
    vmovupd (%r10, %rcx, 8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %rcx, 8)
    add $4, %rcx
    jmp .Lmm3_j_vec_loop

.Lmm3_j_scalar_loop:
    cmp %rcx, %r15
    jge .Lmm3_j_done
    vmovsd (%rax, %rcx, 8), %xmm1
    vmovsd (%r10, %rcx, 8), %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10, %rcx, 8)
    inc %rcx
    jmp .Lmm3_j_scalar_loop

.Lmm3_j_done:
    inc %rsi
    add %r8, %rax
    jmp .Lmm3_k_loop

.Lmm3_k_done:
    add %r9, %r11
    add %r8, %r10
    inc %rdi
    jmp .Lmm3_i_loop

.Lmm3_i_done:


    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
