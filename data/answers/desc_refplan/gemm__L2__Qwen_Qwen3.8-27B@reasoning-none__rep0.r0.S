    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbx
    subq $32, %rsp

    # Save arguments to local variables / scratch registers
    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta
    movq %rdi, %r12   # ni
    movq %rsi, %r13   # nj
    movq %rdx, %r14   # nk
    lea  (%rcx), %r15 # C
    lea  (%r8), %r16  # A
    lea  (%r9), %r17  # B

    # broadcast beta to ymm
    movsd (%rsp), %xmm0  # alpha (not needed yet, keep in xmm0)
    # Actually, let's be careful. alpha is in xmm0, beta in xmm1.
    # We need to save them or reload. Let's keep them in registers.
    # Actually, in System V, doubles come in xmm0, xmm1, xmm2, ...
    # So alpha is in xmm0, beta is in xmm1.
    # Let's broadcast beta to ymm for vector operations.
    vbroadcastsd %xmm1, %ymm5   # ymm5 = beta
    vshufps %xmm1, %xmm1, %xmm1  # not needed if we use broadcast

    # Compute vector columns: nj & -4
    andq $-4, %r13
    movq %r13, %rbx  # rbx = number of vector columns (nj aligned to 4)

    # r15 = C pointer, r16 = A pointer, r17 = B pointer
    # Loop over rows of C (i = 0 to ni-1)
.Lrow_loop:
    # For each row i:
    # 1. Scale C[i] by beta: C[i][j] *= beta
    #    Vector part: j = 0 to rbx-4 step 4
    #    Scalar part: j = rbx to nj-1
    movq %r15, %r10  # r10 = current C row pointer
    movq %rbx, %r11  # r11 = remaining vector columns

    # Vector scale by beta
    movq %r13, %r12  # r12 = nj (for scalar part)
    movq %r11, %r13  # r13 = vector columns remaining
.Lbeta_vec:
    vmulpd %ymm5, (%r10), %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vmulps %xmm3, %xmm3, %xmm3  # not needed
    vmulps %ymm5, %ymm2, %ymm2  # wrong, let me redo
    vzeroupper  # not yet
    .code 32  # not needed
    .code 64
    # Let me restart this section more carefully.

    # Actually, let me rewrite the whole thing more carefully.
    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbx
    subq $32, %rsp

    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta
    movq %rdi, %r12   # ni
    movq %rsi, %r13   # nj
    movq %rdx, %r14   # nk
    lea  (%rcx), %r15 # C
    lea  (%r8), %r16  # A
    lea  (%r9), %r17  # B

    # r15 = C, r16 = A, r17 = B
    # r12 = ni, r13 = nj, r14 = nk

    # Vector columns: rbx = nj & -4
    movq %r13, %rbx
    andq $-4, %rbx

    # ymm5 = beta broadcast
    vextractf128 $0, %ymm1, %xmm2
    vbroadcastsd %xmm2, %ymm5

    # Row loop: i = 0 to ni-1
    movq $0, %r11  # r11 = i (row index)
.Lrow_loop:
    # C row pointer: r15 + r11 * 8 * nj
    # But we can just advance pointers. Let's use a different approach.
    # r15 = current C row, r16 = current A row
    # We'll advance them at the end of each row.

    # For row i:
    # Step 1: Scale C[i] by beta
    #   Vector: for j in 0..rbx-4 step 4
    #   Scalar: for j in rbx..nj-1
    movq %r15, %r10  # r10 = C row pointer
    movq %rbx, %r11  # r11 = vector columns remaining (multiple of 4)

    # Vector scale: C[i][j..j+3] *= beta
    # We need to load, multiply, store.
    # Let's use a loop with r11 counting down by 4.
    movq %r13, %r12  # r12 = nj (for scalar loop bounds)
.Lbeta_vec_loop:
    cmpl $4, %r11
    jle 2f  # if less than 4, skip (shouldn't happen since rbx is multiple of 4, but if 0, skip)
    vmovupd (%r10), %ymm2
    vmulpd %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    addq $32, %r10  # 4 doubles = 32 bytes
    subq $4, %r11
    jmp .Lbeta_vec_loop
2:
    # Scalar scale: for j from rbx to nj-1
    movq %rbx, %r11  # start index
    movq %r13, %r12  # end index (nj)
    jae 2f  # if rbx >= nj, skip (shouldn't happen)
.Lbeta_scalar_loop:
    cmpl $1, %r11
    jge 2f
    movsd (%r10, %r11, 8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%r10, %r11, 8)
    incq %r11
    jmp .Lbeta_scalar_loop
2:

    # Step 2: Compute dot products for each column j
    # For k = 0 to nk-1:
    #   s = alpha * A[i][k]
    #   For j = 0 to nj-1:
    #     C[i][j] += s * B[k][j]
    # Vector: j in steps of 4, scalar: remainder
    movq $0, %r11  # r11 = k
.Lk_loop:
    cmpl $1, %r11
    jge .Lend_k
    # s = alpha * A[i][k]
    # A row pointer: r16, A[i][k] is at r16 + k*8 (since A is ni x nk, row i, col k)
    # Wait, A is ni x nk, so A[i][k] is at offset i*nk + k in A.
    # But we're iterating over rows, and r16 points to A[i] (current row of A).
    # A[i][k] is at r16 + k*8.
    movsd (%r16, %r11, 8), %xmm2
    vmulpd %xmm0, %xmm2, %xmm2  # s = alpha * A[i][k]
    # Broadcast s to ymm
    vshufps %xmm2, %xmm2, %xmm2  # not the right way to broadcast
    # Let's use vbroadcastsd
    vextractf128 $0, %ymm2, %xmm3
    vbroadcastsd %xmm3, %ymm3  # ymm3 = s broadcast

    # B row k pointer: r17 + k * 8 * nj
    # We need to compute B[k] pointer. Let's keep a pointer.
    # r10 = B row k pointer
    # Actually, we need to advance B pointer each k.
    # Let's use r10 as B row pointer, and advance it by 8*nj each k.
    # But we need to reset it for each i. Let's handle this.

    # Let me restructure: before the k loop, set up B row pointer.
    # Actually, let me use a different approach. Let's keep r10 as B row pointer
    # and r15 as C row pointer, and advance them.

    # Let me redo this more carefully. I'll use a cleaner structure.

    # I realize I'm making this too complicated. Let me just write it cleanly.

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbx
    subq $32, %rsp

    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta
    movq %rdi, %r12   # ni
    movq %rsi, %r13   # nj
    movq %rdx, %r14   # nk
    movq %rcx, %r15   # C
    movq %r8,  %r16   # A
    movq %r9,  %r17   # B

    # rbx = nj & -4 (vector columns)
    movq %r13, %rbx
    andq $-4, %rbx

    # ymm5 = beta
    vextractf128 $0, %ymm1, %xmm2
    vbroadcastsd %xmm2, %ymm5

    # Row loop
    movq $0, %r11  # i
.Lrow_loop:
    cmpl $1, %r11
    jge .Lend_rows

    # C row pointer = r15 + i * 8 * nj
    # A row pointer = r16 + i * 8 * nk
    # We'll compute these, but it's easier to just use offsets.
    # Let's use r10 for C row, r9 for A row (r9 was B, but we saved it to r17)
    # Wait, r9 is B. Let me use r10 for C row, r11 for A row... no, r11 is i.
    # Let me use r10 = C row pointer, and compute A row pointer separately.

    # C row: r15 + r11 * (8 * r13)
    # A row: r16 + r11 * (8 * r14)
    movq %r15, %r10  # C row start
    # We'll advance by 8*nj each row
    # A row start:
    movq %r16, %r11  # A row start... but r11 is i. Let me use a different register.

    # Let me just use the direct offset approach.
    # C row pointer:
    #   r15 + r11 * r13 * 8
    # A row pointer:
    #   r16 + r11 * r14 * 8

    # For simplicity, let's compute C row and A row pointers at the start of each row.
    # C row pointer:
    movq %r11, %rax
    imulq %r13, %rax
    salq $3, %rax  # * 8
    lea (%r15, %rax), %r10  # r10 = C row pointer

    # A row pointer:
    movq %r11, %rax
    imulq %r14, %rax
    salq $3, %rax
    lea (%r16, %rax), %r11  # r11 = A row pointer

    # Step 1: Scale C row by beta
    # Vector: j = 0 to rbx-4 step 4
    movq %r10, %rax  # rax = C row pointer for scaling
    movq %rbx, %r11  # r11 = vector columns remaining
    # Wait, I just used r11 for A row pointer. Let me fix this.
    # Let me use r12 for A row pointer.

    # OK let me just be very careful with registers.
    # r12 = ni, r13 = nj, r14 = nk, r15 = C, r16 = A, r17 = B
    # rbx = nj & -4
    # ymm5 = beta
    # For the row loop, I'll use:
    #   r10 = C row pointer
    #   r11 = A row pointer
    #   r12 = B row pointer (changes with k)
    #   rax, rcx, rdx = temporaries

    # Recompute:
    # C row pointer:
    movq %r11, %rax
    imulq %r13, %rax
    salq $3, %rax
    lea (%r15, %rax), %r10  # r10 = C row

    # A row pointer:
    movq %r11, %rax
    imulq %r14, %rax
    salq $3, %rax
    lea (%r16, %rax), %r11  # r11 = A row

    # Scale C row by beta
    # Vector part
    movq %r10, %rax  # rax = C row for scaling
    movq %rbx, %r12  # r12 = vector columns remaining (nj & -4)
    # Wait, I keep using r12 for ni. Let me use rcx for ni... no, rcx is C.
    # Let me just be very explicit.

    # I'll use:
    # r12 = ni, r13 = nj, r14 = nk, r15 = C, r16 = A, r17 = B, rbx = nj&-4
    # r10 = C row, r11 = A row, r12 = B row (temp), rax = temp1, rcx = temp2, rdx = temp3

    # Scale C row by beta - vector
    movq %r10, %rax  # rax = C row pointer
    movq %rbx, %r12  # r12 = vector columns remaining
    # r12 was ni! Let me use rdx for vector columns remaining.
    movq %rbx, %rdx  # rdx = vector columns remaining
.Lbeta_vec:
    cmpl $4, %rdx
    jle 1f
    vmovupd (%rax), %ymm2
    vmulpd %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq $32, %rax
    subq $4, %rdx
    jmp .Lbeta_vec
1:
    # Scalar part: from rbx to nj-1
    movq %rbx, %rdx  # rdx = column index
    movq %r13, %r12  # r12 = nj
.Lbeta_scalar:
    cmpl $1, %rdx
    jge 2f
    movsd (%rax, %rdx, 8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%rax, %rdx, 8)
    incq %rdx
    jmp .Lbeta_scalar
2:

    # Step 2: k loop
    # For k = 0 to nk-1:
    #   s = alpha * A[i][k]  (A row is at r11, so A[i][k] = r11 + k*8)
    #   B row k = r17 + k * 8 * nj
    #   For j: C[i][j] += s * B[k][j]
    movq $0, %rdx  # rdx = k
.Lk_loop:
    cmpl $1, %rdx
    jge .Lend_k

    # s = alpha * A[i][k]
    movsd (%r11, %rdx, 8), %xmm2
    vmulpd %xmm0, %xmm2, %xmm2
    vextractf128 $0, %ymm2, %xmm3
    vbroadcastsd %xmm3, %ymm3  # ymm3 = s

    # B row k pointer = r17 + k * 8 * nj
    movq %rdx, %rax
    imulq %r13, %rax
    salq $3, %rax
    lea (%r17, %rax), %r12  # r12 = B row k pointer

    # Vector part: j = 0 to rbx-4 step 4
    movq %r10, %rax  # rax = C row pointer
    movq %r12, %rcx  # rcx = B row pointer
    movq %rbx, %rdx  # rdx = vector columns remaining... wait, rdx is k!
    # Let me use r12 for B row, and use a different register for the vector column count.
    # Actually, I'll just reload rbx each time since it's a constant.

    # Let me use r8 as a scratch for the inner loop (it's caller-saved, so OK).
    movq %rbx, %r8  # r8 = vector columns remaining

.Lk_vec:
    cmpl $4, %r8
    jle 1f
    vmovupd (%rcx), %ymm2
    vmulpd %ymm3, %ymm2, %ymm2
    vmovupd (%rax), %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq $32, %rax
    addq $32, %rcx
    subq $4, %r8
    jmp .Lk_vec
1:
    # Scalar part: from rbx to nj-1
    movq %rbx, %r8  # r8 = column index
    movq %r13, %r9  # r9 = nj (r9 was B, but we saved it to r17, so it's OK to use)
.Lk_scalar:
    cmpl $1, %r8
    jge 2f
    movsd (%rcx, %r8, 8), %xmm2
    vmulpd %xmm2, %xmm3, %xmm2  # wrong, s is in ymm3, need to extract
    # Actually, s is in ymm3, but for scalar we just need the value.
    # Let me extract it.
    # Actually, I can just use the scalar multiply with the scalar s.
    # s = alpha * A[i][k] is in xmm2 from the multiply above... but I overwrote it.
    # Let me recompute or save s.
    # Actually, I'll just use the first 8 bytes of ymm3 as the scalar s.
    vextractf128 $0, %ymm3, %xmm4  # xmm4 = s (scalar, low double)
    movsd (%rcx, %r8, 8), %xmm2
    vmulpd %xmm2, %xmm4, %xmm2
    movsd (%rax, %r8, 8), %xmm4
    vaddpd %xmm2, %xmm4, %xmm4
    movsd %xmm4, (%rax, %r8, 8)
    incq %r8
    jmp .Lk_scalar
2:

    # Advance k
    incq %rdx  # rdx = k... wait, I used rdx for k at the start of the k loop, but then overwrote it.
    # Let me fix: I used rdx for k, but then in the vector part I used rdx for column count.
    # Let me use r9 for k.

    # I'm getting confused. Let me just rewrite the whole thing cleanly.

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbx
    subq $32, %rsp

    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta
    movq %rdi, %r12   # ni
    movq %rsi, %r13   # nj
    movq %rdx, %r14   # nk
    movq %rcx, %r15   # C
    movq %r8,  %r16   # A
    movq %r9,  %r17   # B

    # rbx = nj & -4
    movq %r13, %rbx
    andq $-4, %rbx

    # ymm5 = beta
    vextractf128 $0, %ymm1, %xmm2
    vbroadcastsd %xmm2, %ymm5

    # Row loop: i = 0 to ni-1
    movq $0, %r11  # i
.Lrow_loop:
    cmpl $1, %r11
    jge .Lend_rows

    # C row pointer: C + i * 8 * nj
    movq %r11, %rax
    imulq %r13, %rax
    salq $3, %rax
    lea (%r15, %rax), %r10  # r10 = C row

    # A row pointer: A + i * 8 * nk
    movq %r11, %rax
    imulq %r14, %rax
    salq $3, %rax
    lea (%r16, %rax), %r11  # r11 = A row

    # Scale C row by beta
    # Vector: j = 0 to rbx-4 step 4
    movq %r10, %rax  # rax = C row
    movq %rbx, %r12  # r12 = vector columns remaining (nj & -4)
    # r12 was ni! I need to save ni somewhere else or recompute.
    # Actually, ni is in r12. Let me save ni to a different register.
    # Let me use r13 for ni, r14 for nj, r15 for nk... no, that conflicts.
    # Let me just use r8 for ni (caller-saved, OK).
    # Wait, I already used r8 for A. Let me use rcx for ni... no, rcx is C.
    # Let me just recompute ni from the original rdi if needed, but I don't need ni inside the row loop except for the loop counter.
    # The row loop uses r11 as i, and compares to ni. So I need ni.
    # Let me save ni to r12 and use r13 for nj, r14 for nk.
    # But I already have r13 = nj, r14 = nk. And r12 = ni.
    # In the vector scale, I'm using r12 for vector columns remaining, which conflicts with ni.
    # Let me use rdx for vector columns remaining.
    movq %rbx, %rdx  # rdx = vector columns remaining
.Lbeta_vec:
    cmpl $4, %rdx
    jle 1f
    vmovupd (%rax), %ymm2
    vmulpd %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq $32, %rax
    subq $4, %rdx
    jmp .Lbeta_vec
1:
    # Scalar: j = rbx to nj-1
    movq %rbx, %rdx  # rdx = column index
    movq %r13, %r12  # r12 = nj (temp, overwrites ni, but we don't need ni here)
.Lbeta_scalar:
    cmpl $1, %rdx
    jge 2f
    movsd (%rax, %rdx, 8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%rax, %rdx, 8)
    incq %rdx
    jmp .Lbeta_scalar
2:

    # K loop: k = 0 to nk-1
    movq $0, %r12  # r12 = k
.Lk_loop:
    cmpl $1, %r12
    jge .Lend_k

    # s = alpha * A[i][k]
    movsd (%r11, %r12, 8), %xmm2  # A row is at r11, A[i][k] at r11 + k*8
    vmulpd %xmm0, %xmm2, %xmm2
    vextractf128 $0, %ymm2, %xmm3
    vbroadcastsd %xmm3, %ymm3  # ymm3 = s

    # B row k pointer: B + k * 8 * nj
    movq %r12, %rax
    imulq %r13, %rax
    salq $3, %rax
    lea (%r17, %rax), %r14  # r14 = B row k pointer (r14 was nk, but we don't need nk here)

    # Vector: j = 0 to rbx-4 step 4
    movq %r10, %rax  # rax = C row
    movq %r14, %rcx  # rcx = B row
    movq %rbx, %rdx  # rdx = vector columns remaining
.Lk_vec:
    cmpl $4, %rdx
    jle 1f
    vmovupd (%rcx), %ymm2
    vmulpd %ymm3, %ymm2, %ymm2
    vmovupd (%rax), %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq $32, %rax
    addq $32, %rcx
    subq $4, %rdx
    jmp .Lk_vec
1:
    # Scalar: j = rbx to nj-1
    vextractf128 $0, %ymm3, %xmm4  # xmm4 = s (scalar)
    movq %rbx, %rdx  # rdx = column index
    movq %r13, %r12  # r12 = nj (temp)
.Lk_scalar:
    cmpl $1, %rdx
    jge 2f
    movsd (%rcx, %rdx, 8), %xmm2
    vmulpd %xmm2, %xmm4, %xmm2
    movsd (%rax, %rdx, 8), %xmm4
    vaddpd %xmm2, %xmm4, %xmm4
    movsd %xmm4, (%rax, %rdx, 8)
    incq %rdx
    jmp .Lk_scalar
2:

    incq %r12  # k++
    jmp .Lk_loop
.Lend_k:

    # Next row
    incq %r11  # i++
    jmp .Lrow_loop
.Lend_rows:

    vzeroupper
    addq $32, %rsp
    popq %rbx
    ret

    .size gemm, .-gemm
