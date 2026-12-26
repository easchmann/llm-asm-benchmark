    .section .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    subq    $16, %rsp

    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    # rbx = nj & -4
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r12 = 8 * nj (stride for C and B rows)
    movq    %rsi, %r12
    salq    $3, %r12

    # r13 = 8 * nk (stride for A rows)
    movq    %rdx, %r13
    salq    $3, %r13

    # Broadcast beta to ymm5
    vpbroadcastq  %xmm1, %ymm5

    .Lrow_loop:
        testq   %rdi, %rdi
        je      .Ldone_rows

        # Scale C row by beta
        movq    %rbx, %rax
        .Lbeta_vec:
            cmpq    %rbx, %rax
            jge     .Lbeta_scalar
            vmovupd   0*(%rcx,%rax,8), %ymm2
            vmulpd    %ymm5, %ymm2, %ymm2
            vmovupd   %ymm2, 0*(%rcx,%rax,8)
            addq      $4, %rax
            jmp     .Lbeta_vec
        .Lbeta_scalar:
            movq    %rsi, %r11
            .Lbeta_scalar_loop:
                cmpq    %r11, %rax
                jge     .Lbeta_done
                vmulsd  0*(%rcx,%rax,8), %xmm1, %xmm0
                vmovsd  %xmm0, 0*(%rcx,%rax,8)
                addq    $1, %rax
                jmp     .Lbeta_scalar_loop
            .Lbeta_done:

        # k loop
        xorq    %r11, %r11
        movq    %r9, %r10

        testq   %rdx, %rdx
        jle     .Ladvance_row

        .Lk_loop:
            # s = alpha * A[i][k], A[i][k] at r8
            vmulsd  (%r8), %xmm0, %xmm0
            vpbroadcastq  %xmm0, %ymm2

            # Vector part
            movq    %rbx, %rax
            .Lk_vec:
                cmpq    %rbx, %rax
                jge     .Lk_scalar
                vmovupd   0*(%r10,%rax,8), %ymm3
                vmulpd    %ymm2, %ymm3, %ymm3
                vaddpd    0*(%rcx,%rax,8), %ymm3, %ymm3
                vmovupd   %ymm3, 0*(%rcx,%rax,8)
                addq      $4, %rax
                jmp     .Lk_vec
            .Lk_scalar:
                movq    %rsi, %r11
                .Lk_scalar_loop:
                    cmpq    %r11, %rax
                    jge     .Lk_scalar_done
                    vmulsd  0*(%r10,%rax,8), %xmm0, %xmm1
                    vaddsd  0*(%rcx,%rax,8), %xmm1, %xmm1
                    vmovsd  %xmm1, 0*(%rcx,%rax,8)
                    addq    $1, %rax
                    jmp     .Lk_scalar_loop
                .Lk_scalar_done:

            addq    $1, %r11
            cmpq    %rdx, %r11
            jge     .Ladvance_row
            leaq    8(%r10), %r10   # WRONG - need to advance by 8*nj
            # Actually: r10 += 8*nj = r12
            leaq    (%r10,%r12), %r10
            jmp     .Lk_loop

        .Ladvance_row:
            # Advance rcx by 8*nj, r8 by 8*nk
            leaq    (%rcx,%r12), %rcx
            leaq    (%r8,%r13), %r8
            decq    %rdi
            jmp     .Lrow_loop

    .Ldone_rows:
    vzeroupper
    addq    $16, %rsp
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
