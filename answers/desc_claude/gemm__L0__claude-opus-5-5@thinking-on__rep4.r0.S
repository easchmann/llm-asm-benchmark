# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V arguments:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Each update is computed as a separate multiply then add, (alpha*A[i,k])*B[k,j]
# followed by the add into C. No FMA is used, so the rounding matches the C loop.

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx

    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = nj rounded down to a multiple of 4

    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta in all 4 lanes

.Li:                                # loop over rows i of C and A
    # ---- C[i,:] *= beta ----
    xorl    %eax, %eax
.Ls4:
    cmpq    %rbx, %rax
    jge     .Ls1
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Ls4
.Ls1:                               # scalar tail
    cmpq    %rsi, %rax
    jge     .Lsd
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ls1
.Lsd:
    # ---- for k: C[i,:] += (alpha*A[i,k]) * B[k,:] ----
    movq    %r9, %r10               # r10 = &B[0,0]
    movq    %rdx, %r11              # r11 = k counter
.Lk:
    vmulsd  (%r8), %xmm0, %xmm5     # s = alpha * A[i,k]
    vbroadcastsd %xmm5, %ymm5
    addq    $8, %r8                 # A is read in sequential order
    xorl    %eax, %eax
.Lj4:
    cmpq    %rbx, %rax
    jge     .Lj1
    vmulpd  (%r10,%rax,8), %ymm5, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Lj1:                               # scalar tail
    cmpq    %rsi, %rax
    jge     .Ljd
    vmulsd  (%r10,%rax,8), %xmm5, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lj1
.Ljd:
    leaq    (%r10,%rsi,8), %r10     # next row of B
    decq    %r11
    jnz     .Lk

    leaq    (%rcx,%rsi,8), %rcx     # next row of C
    decq    %rdi
    jnz     .Li

    popq    %rbx
    vzeroupper
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
