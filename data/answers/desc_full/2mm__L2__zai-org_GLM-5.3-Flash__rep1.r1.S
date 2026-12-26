# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes D = alpha*A*B*C + beta*D.
#   A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch).
# tmp holds alpha*A*B as the intermediate product.
#
# GNU assembler, AT&T syntax, System V x86-64 Linux.  AVX only (no AVX-512).

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $72, %rsp

    mov    %rdi, %r12              # ni
    mov    %rsi, %r13              # nj
    mov    %rdx, %r14              # nk
    mov    %rcx, %r15              # nl
    mov    %r8,  %rax
    mov    %rax, -48(%rbp)         # tmp
    mov    %r9,  %rax
    mov    %rax, -56(%rbp)         # A
    mov    16(%rbp), %rax
    mov    %rax, -64(%rbp)         # B
    mov    24(%rbp), %rax
    mov    %rax, -72(%rbp)         # C
    mov    32(%rbp), %rax
    mov    %rax, -80(%rbp)         # D
    vmovsd %xmm0, -88(%rbp)        # alpha
    vmovsd %xmm1, -96(%rbp)        # beta
    vbroadcastsd -88(%rbp), %ymm15 # ymm15 = alpha in every lane
    vbroadcastsd -96(%rbp), %ymm14 # ymm14 = beta in every lane

    # =====================================================================
    # Phase 1: tmp = alpha * A * B
    #   for i in 0..ni-1:
    #     zero tmp row i
    #     for k in 0..nk-1:
    #       a = alpha * A[i][k]  (broadcast to vector)
    #       tmp[i][j] += a * B[k][j]   for j in 0..nj-1
    # =====================================================================
    xor    %rbx, %rbx              # i = 0
.Lp1i:
    cmp    %r12, %rbx
    jge    .Lp1done

    mov    %rbx, %rax
    imul   %r13, %rax
    add    -48(%rbp), %rax
    mov    %rax, %r10              # r10 = trow = tmp + i*nj

    mov    %rbx, %rax
    imul   %r14, %rax
    add    -56(%rbp), %rax
    mov    %rax, %r11              # r11 = arow = A + i*nk

    # zero tmp row
    vxorpd %ymm4, %ymm4, %ymm4
    xor    %rdi, %rdi              # j = 0
.Lp1z:
    mov    %r13, %rax
    sub    %rdi, %rax
    cmp    $4, %rax
    jl     .Lp1zt
    vmovupd %ymm4, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Lp1z
.Lp1zt:
    cmp    %r13, %rdi
    jge    .Lp1zd
    vmovsd %xmm4, (%r10,%rdi,8)
    inc    %rdi
    jmp    .Lp1zt
.Lp1zd:

    xor    %rsi, %rsi              # k = 0
.Lp1k:
    cmp    %r14, %rsi
    jge    .Lp1kd

    # a = alpha * A[i][k], broadcast to ymm2 and xmm2
    vmovsd (%r11,%rsi,8), %xmm3
    vmulsd %xmm15, %xmm3, %xmm3
    vmovsd %xmm3, -104(%rbp)
    vbroadcastsd -104(%rbp), %ymm2

    # r9 = brow = B + k*nj
    mov    %rsi, %rax
    imul   %r13, %rax
    add    -64(%rbp), %rax
    mov    %rax, %r9

    # trow[j] += a * brow[j]
    xor    %rdi, %rdi              # j = 0
.Lp1j:
    mov    %r13, %rax
    sub    %rdi, %rax
    cmp    $4, %rax
    jl     .Lp1jt
    vmulpd (%r9,%rdi,8), %ymm2, %ymm0
    vaddpd (%r10,%rdi,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Lp1j
.Lp1jt:
    cmp    %r13, %rdi
    jge    .Lp1jd
    vmulsd (%r9,%rdi,8), %xmm2, %xmm0
    vmovsd (%r10,%rdi,8), %xmm5
    vaddsd %xmm0, %xmm5, %xmm5
    vmovsd %xmm5, (%r10,%rdi,8)
    inc    %rdi
    jmp    .Lp1jt
.Lp1jd:
    inc    %rsi
    jmp    .Lp1k
.Lp1kd:
    inc    %rbx
    jmp    .Lp1i
.Lp1done:

    # =====================================================================
    # Phase 2: D = beta * D + tmp * C   (row-wise)
    #   for i in 0..ni-1:
    #     scale D row i by beta
    #     for j in 0..nj-1:
    #       t = tmp[i][j] (broadcast)
    #       D[i][l] += t * C[j][l]   for l in 0..nl-1
    # =====================================================================
    xor    %rbx, %rbx              # i = 0
.Lp2i:
    cmp    %r12, %rbx
    jge    .Lp2done

    # r10 = drow = D + i*nl
    mov    %rbx, %rax
    imul   %r15, %rax
    add    -80(%rbp), %rax
    mov    %rax, %r10

    # r11 = trow = tmp + i*nj
    mov    %rbx, %rax
    imul   %r13, %rax
    add    -48(%rbp), %rax
    mov    %rax, %r11

    # drow[l] *= beta
    xor    %rdi, %rdi              # l = 0
.Lp2s:
    mov    %r15, %rax
    sub    %rdi, %rax
    cmp    $4, %rax
    jl     .Lp2st
    vmovupd (%r10,%rdi,8), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Lp2s
.Lp2st:
    cmp    %r15, %rdi
    jge    .Lp2sd
    vmovsd (%r10,%rdi,8), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rdi,8)
    inc    %rdi
    jmp    .Lp2st
.Lp2sd:

    xor    %rsi, %rsi              # j = 0
.Lp2j:
    cmp    %r13, %rsi
    jge    .Lp2jd

    # t = tmp[i][j], broadcast
    vmovsd (%r11,%rsi,8), %xmm3
    vmovsd %xmm3, -104(%rbp)
    vbroadcastsd -104(%rbp), %ymm1

    # r9 = crow = C + j*nl
    mov    %rsi, %rax
    imul   %r15, %rax
    add    -72(%rbp), %rax
    mov    %rax, %r9

    # drow[l] += t * crow[l]
    xor    %rdi, %rdi              # l = 0
.Lp2l:
    mov    %r15, %rax
    sub    %rdi, %rax
    cmp    $4, %rax
    jl     .Lp2lt
    vmulpd (%r9,%rdi,8), %ymm1, %ymm0
    vaddpd (%r10,%rdi,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Lp2l
.Lp2lt:
    cmp    %r15, %rdi
    jge    .Lp2ld
    vmulsd (%r9,%rdi,8), %xmm1, %xmm0
    vaddsd (%r10,%rdi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rdi,8)
    inc    %rdi
    jmp    .Lp2lt
.Lp2ld:
    inc    %rsi
    jmp    .Lp2j
.Lp2jd:
    inc    %rbx
    jmp    .Lp2i
.Lp2done:

    vzeroupper
    add    $72, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm2, .-mm2
