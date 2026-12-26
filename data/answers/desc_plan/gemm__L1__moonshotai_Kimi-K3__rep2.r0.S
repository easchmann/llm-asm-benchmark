    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV args: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
#            rcx=C, r8=A, r9=B
#
# Register use:
#   rbx  = i              rbp  = k              rax  = j (element index)
#   r10  = nj*8 (C/B row byte stride)
#   r11  = nk*8 (A row byte stride)
#   r12  = Crow           r13  = Arow           r14  = Brow
#   r15  = nj4 = nj & -4 (vectorized length)
#   xmm0 = alpha (preserved), xmm1 = beta (preserved)
#   ymm15 = beta broadcast, xmm3/ymm3 = alpha*A[i][k] broadcast
#   ymm4/ymm5, xmm4/xmm5 = temporaries only (xmm0/xmm1 never clobbered)

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r10              # r10 = nj*8
    shlq    $3, %r10
    movq    %rdx, %r11              # r11 = nk*8
    shlq    $3, %r11
    movq    %rsi, %r15              # r15 = nj & -4
    andq    $-4, %r15
    vbroadcastsd %xmm1, %ymm15      # ymm15 = {beta,beta,beta,beta}

    xorl    %ebx, %ebx              # i = 0
    movq    %rcx, %r12              # Crow = C
    movq    %r8, %r13               # Arow = A
    jmp     .Li_test

.Li:
    # ---- beta pass: C[i][j] *= beta ----
    xorl    %eax, %eax              # j = 0
    jmp     .Lbv_test
.Lbv:                               # vector part, 4 doubles/iter
    vmovupd (%r12,%rax,8), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rax,8)
    addq    $4, %rax
.Lbv_test:
    cmpq    %r15, %rax
    jl      .Lbv
.Lbt_test:                          # scalar tail (rax == nj4 on entry)
    cmpq    %rsi, %rax
    jge     .Lbt_done
    vmovsd  (%r12,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # * beta
    vmovsd  %xmm4, (%r12,%rax,8)
    incq    %rax
    jmp     .Lbt_test
.Lbt_done:

    # ---- k loop: rank-1 updates C[i][:] += alpha*A[i][k]*B[k][:] ----
    xorl    %ebp, %ebp              # k = 0
    movq    %r9, %r14               # Brow = B
.Lk_test:
    cmpq    %rdx, %rbp
    jge     .Lk_done
    vmulsd  (%r13,%rbp,8), %xmm0, %xmm3   # xmm3 = alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm3
    xorl    %eax, %eax              # j = 0
    jmp     .Lkv_test
.Lkv:                               # vector part, 4 doubles/iter
    vmovupd (%r14,%rax,8), %ymm4    # B[k][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r12,%rax,8), %ymm5    # C[i][j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r12,%rax,8)
    addq    $4, %rax
.Lkv_test:
    cmpq    %r15, %rax
    jl      .Lkv
.Lkt_test:                          # scalar tail (rax == nj4 on entry)
    cmpq    %rsi, %rax
    jge     .Lkt_done
    vmovsd  (%r14,%rax,8), %xmm4    # B[k][j]
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r12,%rax,8), %xmm5    # C[i][j]
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r12,%rax,8)
    incq    %rax
    jmp     .Lkt_test
.Lkt_done:
    incq    %rbp
    addq    %r10, %r14              # Brow += nj*8
    jmp     .Lk_test
.Lk_done:

    incq    %rbx
    addq    %r10, %r12              # Crow += nj*8
    addq    %r11, %r13              # Arow += nk*8
.Li_test:
    cmpq    %rdi, %rbx
    jl      .Li

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
