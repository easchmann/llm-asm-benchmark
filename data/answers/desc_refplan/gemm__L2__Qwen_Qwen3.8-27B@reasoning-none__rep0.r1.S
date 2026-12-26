    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbx

    # Arguments (System V):
    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta

    # Save callee-saved registers we need
    movq %rdi, %r12   # r12 = ni
    movq %rsi, %r13   # r13 = nj
    movq %rdx, %r14   # r14 = nk
    movq %rcx, %r15   # r15 = C
    movq %r8,  %r16   # r16 = A
    movq %r9,  %r17   # r17 = B

    # rbx = nj & -4 (number of vector columns, multiple of 4)
    movq %r13, %rbx
    andq $-4, %rbx

    # ymm5 = beta broadcast to all 4 lanes
    vextractf128 $0, %ymm1, %xmm2
    vbroadcastsd %xmm2, %ymm5

    # Row loop: i = 0 to ni-1
    movq $0, %r11     # r11 = i (row index)
.Lrow_loop:
    cmpq %r12, %r11
    jge .Lend_rows

    # Compute C row pointer: C + i * 8 * nj
    movq %r11, %rax
    imulq %r13, %rax
    salq $3, %rax
    lea (%r15, %rax), %r10   # r10 = current C row

    # Compute A row pointer: A + i * 8 * nk
    movq %r11, %rax
    imulq %r14, %rax
    salq $3, %rax
    lea (%r16, %rax), %r11   # r11 = current A row

    # === Step 1: Scale C row by beta ===
    # C[i][j] = beta * C[i][j]

    # Vector part: j = 0 to rbx-4, step 4
    movq %r10, %rax       # rax = C row pointer
    movq %rbx, %r8        # r8 = remaining vector columns (count of doubles, multiple of 4)
.Lbeta_vec_loop:
    testq %r8, %r8
    jle .Lbeta_vec_done
    vmovupd (%rax), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq $32, %rax
    subq $4, %r8
    jmp .Lbeta_vec_loop
.Lbeta_vec_done:

    # Scalar part: j = rbx to nj-1
    movq %rbx, %r8        # r8 = column index
    cmpq %r13, %r8
    jge .Lbeta_done
.Lbeta_scalar_loop:
    movsd (%rax, %r8, 8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%rax, %r8, 8)
    incq %r8
    cmpq %r13, %r8
    jl  .Lbeta_scalar_loop
.Lbeta_done:

    # === Step 2: Accumulate alpha * A[i][k] * B[k][j] into C[i][j] for all k ===
    movq $0, %r8          # r8 = k
.Lk_loop:
    cmpq %r14, %r8
    jge .Lk_loop_done

    # s = alpha * A[i][k]
    movsd (%r11, %r8, 8), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vextractf128 $0, %ymm2, %xmm3
    vbroadcastsd %xmm3, %ymm3    # ymm3 = s broadcast

    # B row k pointer: B + k * 8 * nj
    movq %r8, %rax
    imulq %r13, %rax
    salq $3, %rax
    lea (%r17, %rax), %rcx       # rcx = B row k pointer

    # Vector part: j = 0 to rbx-4, step 4
    movq %r10, %rax               # rax = C row
    movq %rbx, %r9                # r9 = remaining vector columns
.Lk_vec_loop:
    testq %r9, %r9
    jle .Lk_vec_done
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vmovupd (%rax), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq $32, %rax
    addq $32, %rcx
    subq $4, %r9
    jmp .Lk_vec_loop
.Lk_vec_done:

    # Scalar part: j = rbx to nj-1
    vextractf128 $0, %ymm3, %xmm4   # xmm4 = s (scalar)
    movq %rbx, %r9                  # r9 = column index
    cmpq %r13, %r9
    jge .Lk_scalar_done
.Lk_scalar_loop:
    movsd (%rcx, %r9, 8), %xmm2
    vmulpd  %xmm2, %xmm4, %xmm2
    movsd (%rax, %r9, 8), %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    movsd %xmm4, (%rax, %r9, 8)
    incq %r9
    cmpq %r13, %r9
    jl  .Lk_scalar_loop
.Lk_scalar_done:

    incq %r8
    jmp .Lk_loop
.Lk_loop_done:

    # Next row
    incq %r11
    jmp .Lrow_loop

.Lend_rows:
    vzeroupper
    popq %rbx
    ret

    .size gemm, .-gemm
