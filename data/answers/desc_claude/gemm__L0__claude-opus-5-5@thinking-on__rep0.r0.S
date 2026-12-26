    .text
    .globl gemm
    .type gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    leaq    0(,%rsi,8), %r12        # row stride of C/B in bytes
    leaq    0(,%rdx,8), %r13        # row stride of A in bytes
    movq    %rsi, %rbx
    andq    $-4, %rbx               # nj rounded down to multiple of 4

    vbroadcastsd %xmm1, %ymm1       # beta in all lanes (low lane still beta)

.Li_loop:
    # ---- scale row C[i,:] by beta ----
    xorq    %rax, %rax
    cmpq    %rbx, %rax
    jge     .Lscale_tail
.Lscale_vec:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lscale_vec
.Lscale_tail:
    cmpq    %rsi, %rax
    jge     .Lscale_done
.Lscale_sc:
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscale_sc
.Lscale_done:

    # ---- k loop ----
    xorq    %r10, %r10              # k
    movq    %r9, %r11               # &B[k,0]
.Lk_loop:
    vmovsd  (%r8,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2     # alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2

    xorq    %rax, %rax
    cmpq    %rbx, %rax
    jge     .Lj_tail
.Lj_vec:
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lj_done
.Lj_sc:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lj_sc
.Lj_done:
    addq    %r12, %r11
    incq    %r10
    cmpq    %rdx, %r10
    jl      .Lk_loop

    # ---- next row ----
    addq    %r12, %rcx
    addq    %r13, %r8
    decq    %rdi
    jnz     .Li_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
