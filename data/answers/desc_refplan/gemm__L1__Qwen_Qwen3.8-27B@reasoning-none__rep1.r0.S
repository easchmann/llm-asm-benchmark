    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx

    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta
    movq    %rsi, %r12          # r12 = nj
    andq    $-4, %rsi
    movq    %rsi, %rbx          # rbx = nj & -4 (number of vector doubles)

    # 8*nj for stride
    leaq    0(, %r12, 8), %r13  # r13 = 8*nj (stride in bytes)

    # Broadcast beta
    movsd   %xmm1, %xmm2
    broadcastsd %xmm2, %ymm5    # ymm5 = beta

    testq   %rdi, %rdi
    je      .Ldone

.Lrow_loop:
    # rcx = C + 8*nj*i, r8 = A + 8*nk*i

    # --- Scale C row by beta ---
    testq   %rbx, %rbx
    jle     .Lbeta_scal

.Lbeta_vec:
    movq    $0, %rax
.Lbeta_vec_loop:
    vmulsd  0(, %rax, 8), %ymm5, %ymm3
    vmovupd %ymm3, 0(, %rax, 8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lbeta_vec_loop
    jmp     .Lbeta_done

.Lbeta_scal:
    movq    %rbx, %rax
    cmpq    %r12, %rax
    je      .Lbeta_done
.Lbeta_scal_loop:
    movsd   0(, %rax, 8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, 0(, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lbeta_scal_loop

.Lbeta_done:

    # --- k-loop ---
    testq   %rdx, %rdx
    je      .Lnext_row

    movq    %r9, %r10           # r10 = B (start of current k-row)

.Lk_loop:
    # s = alpha * A[i][k], A[i][k] at r8
    movsd   (%r8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    broadcastsd %xmm3, %ymm2   # ymm2 = s

    # Vector part: for j=0 to rbx-1 step 4: C[i][j..j+3] += s * B[k][j..j+3]
    testq   %rbx, %rbx
    jle     .Lk_scal

    movq    $0, %rax
.Lk_vec_loop:
    vmulsd  0(%r10, %rax, 8), %ymm2, %ymm4
    vaddsd  0(%rcx, %rax, 8), %ymm4, %ymm4
    vmovupd %ymm4, 0(%rcx, %rax, 8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lk_vec_loop
    jmp     .Lk_vec_done

.Lk_scal:
    movq    %rbx, %rax
    cmpq    %r12, %rax
    je      .Lk_advance
.Lk_scal_loop:
    movsd   0(%r10, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4      # s * B[k][j]
    vaddsd  0(%rcx, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, 0(%rcx, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lk_scal_loop

.Lk_vec_done:
    # Advance: r8 += 8, r10 += 8*nj
    addq    $8, %r8
    addq    %r13, %r10
    decq    %rdx
    jg      .Lk_loop

.Lnext_row:
    # Advance rows: rcx += 8*nj, r8 += 8*nk
    addq    %r13, %rcx
    leaq    0(, %rdx, 8), %rax
    addq    %rax, %r8
    decq    %rdi
    jg      .Lrow_loop

.Ldone:
    popq    %rbx
    vzeroupper
    ret
