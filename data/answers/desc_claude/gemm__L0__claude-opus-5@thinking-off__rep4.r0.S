    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#  rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#  rcx = C, r8 = A, r9 = B

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    # broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14      # alpha
    vbroadcastsd %xmm1, %ymm15      # beta

    # byte strides
    movq    %rsi, %r10
    shlq    $3, %r10                # r10 = nj*8  (row stride of C and B)
    movq    %rdx, %r11
    shlq    $3, %r11                # r11 = nk*8  (row stride of A)

    movq    %rdi, %r12              # i counter
    movq    %rcx, %r13              # C row pointer
    movq    %r8,  %r14              # A row pointer

.Li_loop:
    # ---------- scale C row by beta ----------
    xorq    %rax, %rax              # j = 0
    movq    %rsi, %rbx
    andq    $-16, %rbx              # nj rounded down to multiple of 16
    jle     .Lscale_tail4_pre

.Lscale16:
    vmulpd  (%r13,%rax,8), %ymm15, %ymm0
    vmulpd  32(%r13,%rax,8), %ymm15, %ymm1
    vmulpd  64(%r13,%rax,8), %ymm15, %ymm2
    vmulpd  96(%r13,%rax,8), %ymm15, %ymm3
    vmovupd %ymm0, (%r13,%rax,8)
    vmovupd %ymm1, 32(%r13,%rax,8)
    vmovupd %ymm2, 64(%r13,%rax,8)
    vmovupd %ymm3, 96(%r13,%rax,8)
    addq    $16, %rax
    cmpq    %rbx, %rax
    jl      .Lscale16

.Lscale_tail4_pre:
    movq    %rsi, %rbx
    andq    $-4, %rbx
    cmpq    %rbx, %rax
    jge     .Lscale_tail1

.Lscale4:
    vmulpd  (%r13,%rax,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lscale4

.Lscale_tail1:
    cmpq    %rsi, %rax
    jge     .Lscale_done
.Lscale1:
    vmulsd  (%r13,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lscale1
.Lscale_done:

    # ---------- k loop ----------
    testq   %rdx, %rdx
    jle     .Lnext_i

    movq    %rdx, %r15              # k counter
    movq    %r9,  %rbp              # B row pointer (B + k*nj)
    movq    %r14, %rcx              # A element pointer (A + i*nk + k)

.Lk_loop:
    # s = alpha * A[i*nk + k]
    vbroadcastsd (%rcx), %ymm13
    vmulpd  %ymm14, %ymm13, %ymm13

    xorq    %rax, %rax
    movq    %rsi, %rbx
    andq    $-16, %rbx
    jle     .Lj_tail4_pre

.Lj16:
    vmovupd (%rbp,%rax,8), %ymm0
    vmovupd 32(%rbp,%rax,8), %ymm1
    vmovupd 64(%rbp,%rax,8), %ymm2
    vmovupd 96(%rbp,%rax,8), %ymm3
    vmulpd  %ymm13, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm1, %ymm1
    vmulpd  %ymm13, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm3, %ymm3
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vaddpd  32(%r13,%rax,8), %ymm1, %ymm1
    vaddpd  64(%r13,%rax,8), %ymm2, %ymm2
    vaddpd  96(%r13,%rax,8), %ymm3, %ymm3
    vmovupd %ymm0, (%r13,%rax,8)
    vmovupd %ymm1, 32(%r13,%rax,8)
    vmovupd %ymm2, 64(%r13,%rax,8)
    vmovupd %ymm3, 96(%r13,%rax,8)
    addq    $16, %rax
    cmpq    %rbx, %rax
    jl      .Lj16

.Lj_tail4_pre:
    movq    %rsi, %rbx
    andq    $-4, %rbx
    cmpq    %rbx, %rax
    jge     .Lj_tail1

.Lj4:
    vmovupd (%rbp,%rax,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lj4

.Lj_tail1:
    cmpq    %rsi, %rax
    jge     .Lj_done
.Lj1:
    vmovsd  (%rbp,%rax,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lj1
.Lj_done:

    addq    $8, %rcx                # next A element (k+1)
    addq    %r10, %rbp              # next B row
    subq    $1, %r15
    jg      .Lk_loop

.Lnext_i:
    addq    %r10, %r13              # C += nj
    addq    %r11, %r14              # A += nk
    subq    $1, %r12
    jg      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
