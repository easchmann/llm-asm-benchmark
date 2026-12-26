.globl gemm
gemm:
    pushq %rbx
    vzeroupper

    # Preserve alpha and beta in xmm registers for scalar use later.
    vmovapd %xmm0, %xmm0          # alpha (kept)
    vmovapd %xmm1, %xmm1          # beta  (kept)

    # Compute rbx = nj & ~3  (vector-aligned count)
    movq %rsi, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5 (4 doubles)
    vbroadcastsd %xmm1, %ymm5

    # Outer loop over rows i (ni iterations)
    movq %rdi, %rdi               # i = ni (count)
.Lrow_loop:
    testq %rdi, %rdi
    jle .Ldone

    # --- beta scaling of current C row ---
    xorq %rax, %rax               # j = 0
.Lbeta_vec:
    cmpq %rbx, %rax
    jge .Lbeta_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    jmp .Lbeta_vec

.Lbeta_scalar:
.Lbeta_scalar_loop:
    cmpq %rsi, %rax
    jge .Lbeta_done
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    jmp .Lbeta_scalar_loop

.Lbeta_done:

    # --- main k loop ---
    xorq %r11, %r11               # k = 0
    movq %r9, %r10                # B pointer for current k
.Lk_loop:
    cmpq %rdx, %r11
    jge .Lnext_row

    # s = alpha * A[i][k]  (index: i*nk + k)
    movq %r8, %rax                # A row base
    movsd (%r8,%r11,8), %xmm2     # A[i][k]
    mulsd %xmm0, %xmm2            # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2     # broadcast s

    # vector part: j < nj4
    xorq %rax, %rax               # j = 0
.Lvec_jloop:
    cmpq %rbx, %rax
    jge .Lscalar_jloop
    vmovupd (%rcx,%rax,8), %ymm3      # C[i][j..j+3]
    vmovupd (%r10,%rax,8), %ymm4      # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    jmp .Lvec_jloop

.Lscalar_jloop:
.Lscalar_jloop_loop:
    cmpq %rsi, %rax
    jge .Lnext_k
    movsd (%rcx,%rax,8), %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    jmp .Lscalar_jloop_loop

.Lnext_k:
    addq $8, %r11                 # k++
    addq %rsi, %r10               # r10 += 8*nj
    jmp .Lk_loop

.Lnext_row:
    # advance C row pointer and A row pointer
    movq %rsi, %rax
    shlq $3, %rax                 # 8*nj
    addq %rax, %rcx
    movq %rdx, %rax
    shlq $3, %rax                 # 8*nk
    addq %rax, %r8
    decq %rdi                     # i--
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret
