    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta
    movq    %rsi, %r12          # r12 = nj
    andq    $-4, %rsi
    movq    %rsi, %rbx          # rbx = nj & -4 (vector part length in doubles)

    # 8*nj for stride in bytes
    leaq    0(, %r12, 8), %r13  # r13 = 8*nj

    # Broadcast beta to ymm5 (all 4 double lanes)
    vmovddup %xmm1, %ymm5        # ymm5 = [beta, beta, beta, beta]

    testq   %rdi, %rdi
    je      .Ldone

.Lrow_loop:
    # rcx points to C[i][0], r8 points to A[i][0]

    # --- Scale C row by beta: C[i][j] *= beta for j=0..nj-1 ---
    testq   %rbx, %rbx
    jle     .Lbeta_scal

    movq    $0, %rax
.Lbeta_vec_loop:
    vmovupd (%rcx, %rax, 8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx, %rax, 8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lbeta_vec_loop
    jmp     .Lbeta_done

.Lbeta_scal:
    movq    %rbx, %rax
    cmpq    %r12, %rax
    je      .Lbeta_done
.Lbeta_scal_loop:
    vmovsd  (%rcx, %rax, 8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lbeta_scal_loop

.Lbeta_done:

    # --- k-loop: for k=0..nk-1 ---
    testq   %rdx, %rdx
    je      .Lnext_row

    movq    %r9, %r10           # r10 = B, points to B[k][0]

.Lk_loop:
    # s = alpha * A[i][k]
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3   # xmm3 = alpha * A[i][k]

    # Broadcast s to ymm2
    vmovddup %xmm3, %ymm2           # ymm2 = [s, s, s, s]

    # Vector part: for j=0; j<rbx; j+=4: C[i][j..j+3] += s * B[k][j..j+3]
    testq   %rbx, %rbx
    jle     .Lk_scal

    movq    $0, %rax
.Lk_vec_loop:
    vmovupd (%r10, %rax, 8), %ymm4       # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4          # s * B[k][j..j+3]
    vaddpd  (%rcx, %rax, 8), %ymm4, %ymm4 # C[i][j..j+3] + s*B[k][j..j+3]
    vmovupd %ymm4, (%rcx, %rax, 8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lk_vec_loop
    jmp     .Lk_scal_done

.Lk_scal:
    movq    %rbx, %rax
    cmpq    %r12, %rax
    je      .Lk_scal_done
.Lk_scal_loop:
    vmovsd  (%r10, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4          # s * B[k][j]
    vaddsd  (%rcx, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lk_scal_loop

.Lk_scal_done:
    # Advance pointers: r8 += 8 (next A[i][k+1]), r10 += 8*nj (next B row)
    addq    $8, %r8
    addq    %r13, %r10
    decq    %rdx
    jg      .Lk_loop

.Lnext_row:
    # Advance to next row: rcx += 8*nj, r8 += 8*nk
    addq    %r13, %rcx
    # r8 needs to advance by 8*nk total bytes for the next row
    # r8 has already been advanced through nk elements (nk * 8 bytes)
    # so it's already at the start of the next row of A
    # No additional adjustment needed

    decq    %rdi
    jg      .Lrow_loop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
