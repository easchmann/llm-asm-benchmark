.section .text
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx                    # save callee-saved rbx
    vzeroupper                      # avoid AVX-SSE transition penalties

    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    movq    %rsi, %rbx              # rbx = nj
    andq    $-4, %rbx               # rbx = nj & -4 (vector loop bound)

    vbroadcastsd %xmm1, %ymm5       # ymm5 = broadcast(beta)

    testq   %rdi, %rdi
    jz      .Lend_rows

.Lrow_loop:
    # ---- Scale current row of C by beta ----
    xorq    %rax, %rax              # j = 0
    testq   %rbx, %rbx
    jz      .Lscalar_beta

.Lvec_beta:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .Lvec_beta

.Lscalar_beta:
    cmpq    %rsi, %rax
    jge     .Lbeta_done
.Lscalar_beta_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .Lscalar_beta_loop

.Lbeta_done:
    # ---- k loop ----
    xorq    %r11, %r11              # k = 0
    movq    %r9, %r10               # r10 = B (row k)
    testq   %rdx, %rdx
    jz      .Lk_done

.Lk_loop:
    # s = alpha * A[i][k]
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2       # ymm2 = broadcast(s)

    # Vector part over j
    xorq    %rax, %rax
    testq   %rbx, %rbx
    jz      .Lscalar_k

.Lvec_k:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .Lvec_k

.Lscalar_k:
    cmpq    %rsi, %rax
    jge     .Lk_iter_done
.Lscalar_k_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .Lscalar_k_loop

.Lk_iter_done:
    leaq    (%r10,%rsi,8), %r10     # advance B row: r10 += 8*nj
    incq    %r11
    cmpq    %rdx, %r11
    jne     .Lk_loop

.Lk_done:
    # Advance to next row of C and A
    leaq    (%rcx,%rsi,8), %rcx     # C += 8*nj
    leaq    (%r8,%rdx,8), %r8       # A += 8*nk
    decq    %rdi
    jnz     .Lrow_loop

.Lend_rows:
    vzeroupper
    popq    %rbx
    ret

.size gemm, .-gemm
