    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx

    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta
    movq    %rsi, %r12          # r12 = nj
    andq    $-4, %rsi
    movq    %rsi, %rbx          # rbx = nj & -4 (vector part length in doubles)

    # 8*nj for stride in bytes
    leaq    0(, %r12, 8), %r13  # r13 = 8*nj

    # Broadcast beta to ymm5 (all 4 double lanes)
    movsd   %xmm1, %xmm2
    vmovddup %xmm2, %xmm3          # xmm3 = [beta, beta]
    vinsertf128 $1, %xmm3, %ymm5, %ymm5  # ymm5 = [beta, beta, beta, beta]

    testq   %rdi, %rdi
    je      .Ldone

.Lrow_loop:
    # rcx points to C[i][0], r8 points to A[i][0]

    # --- Scale C row by beta: C[i][j] *= beta for j=0..nj-1 ---
    testq   %rbx, %rbx
    jle     .Lbeta_scal

.Lbeta_vec:
    movq    $0, %rax
.Lbeta_vec_loop:
    vmovupd %ymm5, (%rcx, %rax, 8)
    vmulpd  (%rcx, %rax, 8), %ymm5, %ymm3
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
    movsd   (%rcx, %rax, 8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lbeta_scal_loop

.Lbeta_done:

    # --- k-loop: for k=0..nk-1 ---
    testq   %rdx, %rdx
    je      .Lnext_row

    movq    %r9, %r10           # r10 = B + 8*nj*k, initially B

.Lk_loop:
    # s = alpha * A[i][k]
    movsd   (%r8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3   # xmm3 = alpha * A[i][k]

    # Broadcast s to ymm2
    movsd   %xmm3, %xmm4
    vmovddup %xmm4, %xmm4          # xmm4 = [s, s]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2  # ymm2 = [s, s, s, s]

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
    je      .Lk_advance
.Lk_scal_loop:
    movsd   (%r10, %rax, 8), %xmm4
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
    leaq    0(, %rdx, 8), %rax   # 8*nk
    addq    %rax, %r8
    decq    %rdi
    jg      .Lrow_loop

.Ldone:
    popq    %rbx
    vzeroupper
    ret
