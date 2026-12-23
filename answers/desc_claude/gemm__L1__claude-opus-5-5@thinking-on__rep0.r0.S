# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    leaq    0(,%rsi,8), %r12        # row stride of B and C in bytes
    movq    %rsi, %r13
    andq    $-4, %r13               # nj rounded down to a multiple of 4
    vbroadcastsd %xmm1, %ymm3       # beta in all 4 lanes
    movq    %rdi, %r10              # rows remaining

.Lrow:
    # C[i][:] *= beta
    xorl    %eax, %eax
    cmpq    %r13, %rax
    jge     .Lscale_tail
.Lscale4:
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lscale4
.Lscale_tail:
    cmpq    %rsi, %rax
    jge     .Lscale_done
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_tail
.Lscale_done:

    xorl    %r11d, %r11d            # k = 0
    movq    %r9, %rbx               # rbx = &B[0][0]
.Lk:
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2   # t = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax
    cmpq    %r13, %rax
    jge     .Lj_tail
.Lj4:
    vmulpd  (%rbx,%rax,8), %ymm2, %ymm4  # t * B[k][j..j+3]
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4  # C + t*B
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lj4
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lj_done
    vmulsd  (%rbx,%rax,8), %xmm2, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lj_tail
.Lj_done:
    addq    %r12, %rbx              # next row of B
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk

    addq    %r12, %rcx              # next row of C
    leaq    (%r8,%rdx,8), %r8       # next row of A
    decq    %r10
    jnz     .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
