.globl mm2
.text

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # Stack offsets after pushes:
    # [rsp] = r15, [rsp+8] = r14, [rsp+16] = r13
    # [rsp+24] = r12, [rsp+32] = rbx
    # Stack args (original): [rsp+40] = B, [rsp+48] = C, [rsp+56] = D

    # Preserve arguments in callee-saved registers
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %r12          # r12 = nj
    movq %rdx, %r13          # r13 = nk
    movq %rcx, %r14          # r14 = nl
    # r15 = tmp base
    movq %r8, %r15

    # Load stack pointers
    movq 40(%rsp), %rdx      # rdx = B
    movq 48(%rsp), %rcx      # rcx = C
    movq 56(%rsp), %r8       # r8 = D

    # Precompute strides (in bytes):
    # A_row_stride = nk * 8
    movq %r13, %rax
    shlq $3, %rax            # rax = nk * 8
    movq %rax, %r11          # r11 = A_row_stride

    # B_row_stride = nj * 8
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %r10          # r10 = B_row_stride

    # C_row_stride = nl * 8
    movq %r14, %rax
    shlq $3, %rax
    movq %rax, %r9           # r9 = C_row_stride

    # tmp_row_stride = nj * 8 (same as B_row_stride)
    # D_row_stride = nl * 8 (same as C_row_stride)

    # ============================
    # Phase 1: Initialize tmp to 0
    # ============================
    xorq %rax, %rax          # i = 0 (rbx = ni)
init_i:
    cmpq %rbx, %rax
    jge init_done
    # j = 0
    xorq %rcx, %rcx
init_j:
    cmpq %r12, %rcx
    jge init_next_i
    # Check if at least 4 elements remain
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    jle init_vec
    # Scalar store
    vxorpd %ymm0, %ymm0, %ymm0
    # Address: tmp + (i*nj + j)*8
    movq %rax, %rdi
    imulq %r12, %rdi         # i*nj
    addq %rcx, %rdi          # + j
    shlq $3, %rdi            # *8
    addq %r15, %rdi          # + tmp base
    movsd %xmm0, (%rdi)
    incq %rcx
    jmp init_j
init_vec:
    # Vectorized store of 4 zeros
    vxorpd %ymm0, %ymm0, %ymm0
    # Address base
    movq %rax, %rdi
    imulq %r12, %rdi
    addq %rcx, %rdi
    shlq $3, %rdi
    addq %r15, %rdi
    vmovupd %ymm0, (%rdi)
    addq $4, %rcx
    jmp init_j
init_next_i:
    incq %rax
    jmp init_i
init_done:

    # ============================
    # Phase 2: tmp = alpha * A * B
    # ============================
    # Broadcast alpha to all lanes for use later
    # Store alpha in register for repeated use
    vbroadcastsd %xmm0, %ymm8   # ymm8 = alpha (4 copies)

    # Loop i = 0 to ni-1
    xorq %rax, %rax          # i = 0
i_loop1:
    cmpq %rbx, %rax
    jge phase1_done

    # Loop k = 0 to nk-1
    xorq %rdx, %rdx          # k = 0
    movq %rax, %rdi
    imulq %r13, %rdi         # i*nk
    shlq $3, %rdi            # *8
    addq %r9, %rdi           # A + i*nk*8 (pointer to A[i][0])
    movq %rdi, %rsi          # rsi = A_row_ptr

k_loop1:
    cmpq %r13, %rdx
    jge next_i_1

    # Load scalar A[i][k] and multiply by alpha
    movq %rdx, %rdi
    shlq $3, %rdi            # k*8
    addq %rsi, %rdi          # pointer to A[i][k]
    vmovsd (%rdi), %xmm0     # a_val
    vmulpd %ymm8, %ymm0, %ymm0  # alpha * a_val (broadcast happens in the mul)
    # Actually need to broadcast a_val first
    # Fix: broadcast a_val, then multiply by alpha
    vbroadcastsd (%rdi), %ymm9    # ymm9 = a_val (broadcast)
    vmulpd %ymm8, %ymm9, %ymm9    # ymm9 = alpha * a_val (broadcast)

    # Loop over j in steps of 4
    # r15 = tmp base
    # B_row_ptr = B + k*nj*8
    movq %rdx, %rcx
    imulq %r12, %rcx         # k*nj
    shlq $3, %rcx            # *8
    addq 40(%rsp), %rcx      # + B base -> rcx = B_row_ptr

    xorq %r8, %r8            # j = 0
j_loop1:
    leaq 4(%r8), %rdi
    cmpq %r12, %rdi
    jle j_vec1
    # Scalar remainder
    jmp j_scalar1
j_vec1:
    # Load 4 B[k][j..j+3]
    movq %r8, %rdi
    shlq $3, %rdi            # j*8
    addq %rcx, %rdi          # B + (k*nj + j)*8
    vmovupd (%rdi), %ymm0    # B values

    # Multiply by (alpha * a_val)
    vmulpd %ymm9, %ymm0, %ymm0

    # Load 4 tmp[i][j..j+3]
    # tmp_ptr = tmp + (i*nj + j)*8
    movq %rax, %rdi
    imulq %r12, %rdi         # i*nj
    addq %r8, %rdi           # + j
    shlq $3, %rdi            # *8
    addq %r15, %rdi          # + tmp base
    vmovupd (%rdi), %ymm1    # tmp values

    # Add and store
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq $4, %r8
    jmp j_loop1

j_scalar1:
    # Scalar remainder (j from r8 to nj-1)
    movq %r8, %rdi
j_scalar_loop1:
    cmpq %r12, %rdi
    jge k_next_1
    # Compute tmp[i][j] += alpha * A[i][k] * B[k][j]
    # Load B[k][j]
    movq %rdi, %rsi
    shlq $3, %rsi            # j*8
    addq %rcx, %rsi          # B + (k*nj + j)*8
    vmovsd (%rsi), %xmm0     # B_val
    vmulpd %ymm9, %ymm0, %ymm0  # * (alpha * a_val)

    # tmp_ptr
    movq %rax, %rsi
    imulq %r12, %rsi         # i*nj
    addq %rdi, %rsi          # + j
    shlq $3, %rsi
    addq %r15, %rsi
    vmovsd (%rsi), %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)

    incq %rdi
    jmp j_scalar_loop1

k_next_1:
    incq %rdx               # k++
    jmp k_loop1

next_i_1:
    incq %rax               # i++
    jmp i_loop1

phase1_done:

    # ============================
    # Phase 3: D = beta * D + tmp * C
    # ============================
    # Broadcast beta
    vbroadcastsd %xmm1, %ymm8   # ymm8 = beta

    # Loop i = 0 to ni-1
    xorq %rax, %rax          # i = 0
i_loop2:
    cmpq %rbx, %rax
    jge phase2_done

    # Loop j = 0 to nl-1 step 4
    xorq %rcx, %rcx          # j = 0
j_loop2:
    leaq 4(%rcx), %rdx
    cmpq %r14, %rdx
    jle j_vec2
    jmp j_scalar2

j_vec2:
    # Load 4 D[i][j..j+3] and multiply by beta
    # D_ptr = D + (i*nl + j)*8
    movq %rax, %rdx
    imulq %r14, %rdx         # i*nl
    addq %rcx, %rdx          # + j
    shlq $3, %rdx            # *8
    addq 56(%rsp), %rdx      # + D base
    vmovupd (%rdx), %ymm0    # D values
    vmulpd %ymm8, %ymm0, %ymm0  # * beta

    # Loop over k = 0 to nj-1
    xorq %rsi, %rsi          # k = 0
k_loop2:
    cmpq %r12, %rsi
    jge j_next_2

    # tmp[i][k] scalar value
    movq %rax, %rdi
    imulq %r12, %rdi         # i*nj
    addq %rsi, %rdi          # + k
    shlq $3, %rdi            # *8
    addq %r15, %rdi          # + tmp base
    vmovsd (%rdi), %xmm1     # t_val
    vbroadcastsd %xmm1, %ymm1  # broadcast t_val

    # Load 4 C[k][j..j+3]
    # C_ptr = C + (k*nl + j)*8
    movq %rsi, %rdi
    imulq %r14, %rdi         # k*nl
    addq %rcx, %rdi          # + j
    shlq $3, %rdi            # *8
    addq 48(%rsp), %rdi      # + C base
    vmovupd (%rdi), %ymm2    # C values

    # acc += t * C
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %rsi
    jmp k_loop2

j_next_2:
    # Store result back to D
    # D_ptr already in rdx (from earlier computation)
    vmovupd %ymm0, (%rdx)
    addq $4, %rcx
    jmp j_loop2

j_scalar2:
    # Scalar remainder for j
    movq %rcx, %rdx
j_scalar_loop2:
    cmpq %r14, %rdx
    jge next_i_2

    # D[i][j] *= beta
    # D_ptr = D + (i*nl + j)*8
    movq %rax, %rdi
    imulq %r14, %rdi         # i*nl
    addq %rdx, %rdi
    shlq $3, %rdi
    addq 56(%rsp), %rdi
    vmovsd (%rdi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0  # * beta

    # Loop k = 0 to nj-1
    xorq %rsi, %rsi          # k = 0
k_scalar_loop2:
    cmpq %r12, %rsi
    jge j_scalar_next2

    # tmp[i][k]
    movq %rax, %r8
    imulq %r12, %r8          # i*nj
    addq %rsi, %r8
    shlq $3, %r8
    addq %r15, %r8
    vmovsd (%r8), %xmm2      # t_val

    # C[k][j]
    movq %rsi, %r8
    imulq %r14, %r8          # k*nl
    addq %rdx, %r8           # + j
    shlq $3, %r8
    addq 48(%rsp), %r8
    vmovsd (%r8), %xmm3      # c_val

    vmulpd %xmm2, %xmm3, %xmm3
    vaddpd %xmm3, %xmm0, %xmm0

    incq %rsi
    jmp k_scalar_loop2

j_scalar_next2:
    # Store result
    movq %rax, %rdi
    imulq %r14, %rdi
    addq %rdx, %rdi
    shlq $3, %rdi
    addq 56(%rsp), %rdi
    vmovsd %xmm0, (%rdi)

    incq %rdx
    jmp j_scalar_loop2

next_i_2:
    incq %rax
    jmp i_loop2

phase2_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
