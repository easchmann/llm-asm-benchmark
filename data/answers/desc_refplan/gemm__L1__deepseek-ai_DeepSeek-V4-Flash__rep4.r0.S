    .text
    .globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# System V: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
#          xmm0=alpha, xmm1=beta

gemm:
    pushq   %rbx
    vzeroupper

    # rbx = nj & ~3  (number of full 4-column vector iterations)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta into ymm5
    vbroadcastsd %xmm1, %ymm5

    # rdi = row counter (ni)
    movq    %rdi, %r15

    # rcx = current row of C, r8 = current row of A
    # (already in regs)

row_loop:
    testq   %rsi, %rsi
    jz      .Lscalar_scale

    # ---- Vector scale: C[i][j..j+3] *= beta ----
    xorl    %eax, %eax
.Lscale_vec:
    cmpq    %rbx, %rax
    jge     .Lscale_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec

.Lscale_scalar:
    # Scalar tail (nj % 4)
    cmpq    %rsi, %rax
    jge     .Lscale_done
.Lscale_tail:
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscale_tail
.Lscale_done:

    # ---- k-loop ----
    xorl    %r11d, %r11d          # k = 0
    movq    %r9, %r10             # r10 = row 0 of B

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    # s = alpha * A[i][k]
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # ---- Vector part: j < rbx ----
    xorl    %eax, %eax
.Lb_vec:
    cmpq    %rbx, %rax
    jge     .Lb_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lb_vec

.Lb_scalar:
    cmpq    %rsi, %rax
    jge     .Lb_done
.Lb_tail:
    movsd   (%r10,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lb_tail
.Lb_done:

    incq    %r11
    addq    %rsi, %r10            # advance B row by nj
    imulq   $8, %rsi, %r12
    addq    %r12, %r10
    jmp     .Lk_loop
.Lk_done:

    # advance C row and A row for next i
    imulq   $8, %rsi, %r12
    addq    %r12, %rcx
    imulq   $8, %rdx, %r12
    addq    %r12, %r8

    decq    %r15
    jnz     row_loop

.Lend:
    vzeroupper
    popq    %rbx
    ret
