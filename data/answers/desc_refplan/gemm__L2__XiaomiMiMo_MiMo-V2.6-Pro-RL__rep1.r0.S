        .text
        .p2align 4,,15
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx

        # rbx = nj & -4 : number of columns handled by the 4-wide vector part
        movq    %rsi, %rbx
        andq    $-4, %rbx

        # ymm5 = beta broadcast to four double lanes (used in the beta pass)
        vbroadcastsd %xmm1, %ymm5

        # rdi = rows left, rcx = current row of C, r8 = current row of A,
        # r9 = B base, r10 = current row of B, r11 = k counter
.Lrow:
        # ---------- (a) C[i][:] *= beta ----------
        xorl    %eax, %eax
        testq   %rbx, %rbx
        jz      .Lbeta_scalar
.Lbeta_vector:
        vmovupd (%rcx,%rax,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lbeta_vector
.Lbeta_scalar:
        # rax already holds the first column of the scalar part
        cmpq    %rsi, %rax
        jge     .Lbeta_done
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lbeta_scalar
.Lbeta_done:

        # ---------- (b) C[i][:] += alpha * A[i][k] * B[k][:] ----------
        movq    %rdx, %r11              # k counter (nk)
        movq    %r9, %r10               # row k of B starts at B
.Lk:
        vmovsd  (%r8), %xmm2            # A[i][k]
        vmulsd  %xmm0, %xmm2, %xmm2     # s = alpha * A[i][k]
        vbroadcastsd %xmm2, %ymm2       # ymm2 = s,s,s,s (xmm2 low lane = s)

        xorl    %eax, %eax
        testq   %rbx, %rbx
        jz      .Lacc_scalar
.Lacc_vector:
        vmovupd (%r10,%rax,8), %ymm3    # B[k][j..j+3]
        vmulpd  %ymm2, %ymm3, %ymm3     # s * B
        vmovupd (%rcx,%rax,8), %ymm4    # C[i][j..j+3]
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lacc_vector
.Lacc_scalar:
        cmpq    %rsi, %rax
        jge     .Lacc_done
        vmovsd  (%r10,%rax,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3     # xmm2 low lane holds s
        vmovsd  (%rcx,%rax,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lacc_scalar
.Lacc_done:

        addq    $8, %r8                 # A[i][k+1]; ends at start of row i+1
        leaq    (%r10,%rsi,8), %r10     # row k+1 of B
        decq    %r11
        jnz     .Lk

        # ---------- (c) next row ----------
        leaq    (%rcx,%rsi,8), %rcx     # next row of C
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
