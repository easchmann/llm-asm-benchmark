        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx

        movq    %rsi, %rbx
        andq    $-4, %rbx               # rbx = nj & -4 : end of vector part
        vbroadcastsd %xmm1, %ymm5       # ymm5 = beta, beta, beta, beta
        # rbx = vector col limit, rsi = nj, rdx = nk, rcx = &C row, r8 = &A row
        # r9 = B, rdi = rows left, r10 = &B[k] row, r11 = k, rax = j

        .p2align 4
.Lrow:
        # ---------- C[i][0..nj) *= beta ----------
        xorq    %rax, %rax
        testq   %rbx, %rbx
        jz      .Lbscal
        .p2align 4
.Lbvec:
        vmovupd (%rcx,%rax,8), %ymm3        # unaligned load of C[i][j..j+3]
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lbvec
.Lbscal:
        movq    %rbx, %rax
.Lbsloop:
        cmpq    %rsi, %rax
        jge     .Lbdone
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lbsloop
.Lbdone:

        # ---------- for k = 0..nk: C += (alpha*A[i][k]) * B[k][j] ----------
        xorq    %r11, %r11
        movq    %r9, %r10                   # r10 = &B[0][0]
.Lk:
        cmpq    %rdx, %r11
        jge     .Lkdone

        vmovsd  (%r8,%r11,8), %xmm3         # A[i][k]
        vmulsd  %xmm0, %xmm3, %xmm3         # s = alpha * A[i][k]  (same roundings as C)
        vbroadcastsd %xmm3, %ymm2           # ymm2 = s,s,s,s

        xorq    %rax, %rax
        testq   %rbx, %rbx
        jz      .Lascal
        .p2align 4
.Lasvec:
        vmovupd (%rcx,%rax,8), %ymm3        # C[i][j..j+3]
        vmovupd (%r10,%rax,8), %ymm4        # B[k][j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lasvec
.Lascal:
        movq    %rbx, %rax
.Lasloop:
        cmpq    %rsi, %rax
        jge     .Lknext
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm2, %xmm4 # low lane of ymm2 is s
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lasloop
.Lknext:
        leaq    (%r10,%rsi,8), %r10         # next row of B (8*nj bytes)
        incq    %r11
        jmp     .Lk
.Lkdone:
        leaq    (%rcx,%rsi,8), %rcx         # next row of C
        leaq    (%r8,%rdx,8), %r8           # next row of A
        decq    %rdi
        jnz     .Lrow

        popq    %rbx
        vzeroupper
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
