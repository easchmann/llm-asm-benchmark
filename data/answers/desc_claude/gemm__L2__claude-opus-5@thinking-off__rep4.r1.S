    .text
    .globl gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk
# xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B
#
# Computes C = alpha*A*B + beta*C
#   A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
#
# Stack frame (after prologue):
#   -8(%rbp)  = saved rbx
#   -16(%rbp) = saved r12
#   -24(%rbp) = saved r13
#   -32(%rbp) = saved r14
#   -40(%rbp) = saved r15
#   -48(%rbp) = scratch slot for ni     <-- inside the "sub $32" area
#   -56..-80  = unused padding

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp

#define NI  -48(%rbp)

    # ----- stash parameters -----
    mov     %rdi, NI                # ni  (spilled; needed only in outer loop)
    mov     %rsi, %r13              # nj
    mov     %rdx, %r14              # nk
    mov     %rcx, %r15              # C base
    mov     %r8,  %r11              # A base
    mov     %r9,  %r12              # B base

    vbroadcastsd %xmm0, %ymm15      # alpha (kept for whole function)
    vbroadcastsd %xmm1, %ymm14      # beta

    # ===============================================================
    # Phase 1:  C = beta * C   over the ni*nj contiguous elements
    # ===============================================================
    mov     NI, %rax
    imul    %r13, %rax              # total = ni*nj
    xor     %rbx, %rbx              # idx = 0

    mov     %rax, %r10
    and     $-16, %r10
    jz      .Lb4_pre

.Lb16:
    vmulpd  (%r15,%rbx,8),   %ymm14, %ymm0
    vmulpd  32(%r15,%rbx,8), %ymm14, %ymm1
    vmulpd  64(%r15,%rbx,8), %ymm14, %ymm2
    vmulpd  96(%r15,%rbx,8), %ymm14, %ymm3
    vmovupd %ymm0, (%r15,%rbx,8)
    vmovupd %ymm1, 32(%r15,%rbx,8)
    vmovupd %ymm2, 64(%r15,%rbx,8)
    vmovupd %ymm3, 96(%r15,%rbx,8)
    add     $16, %rbx
    cmp     %r10, %rbx
    jb      .Lb16

.Lb4_pre:
    mov     %rax, %r10
    and     $-4, %r10
    cmp     %r10, %rbx
    jae     .Lb1_pre

.Lb4:
    vmulpd  (%r15,%rbx,8), %ymm14, %ymm0
    vmovupd %ymm0, (%r15,%rbx,8)
    add     $4, %rbx
    cmp     %r10, %rbx
    jb      .Lb4

.Lb1_pre:
    cmp     %rax, %rbx
    jae     .Lbeta_done

.Lb1:
    vmulsd  (%r15,%rbx,8), %xmm14, %xmm0
    vmovsd  %xmm0, (%r15,%rbx,8)
    inc     %rbx
    cmp     %rax, %rbx
    jb      .Lb1

.Lbeta_done:

    # ===============================================================
    # Phase 2:  C += alpha * A * B      (i, k, j order)
    #
    # register map for the loop nest:
    #   r15 = C row pointer   (C + i*nj)
    #   r11 = A row pointer   (A + i*nk)
    #   r12 = B base
    #   r13 = nj              r14 = nk
    #   rbx = nj & ~15        rdx = nj & ~3
    #   rax = i               r10 = k        rsi = B row ptr
    #   rcx = j
    #   ymm15 = alpha broadcast
    # ===============================================================
    mov     %r13, %rbx
    and     $-16, %rbx              # nj16
    mov     %r13, %rdx
    and     $-4,  %rdx              # nj4

    xor     %rax, %rax              # i = 0

.Li_loop:
    mov     %r12, %rsi              # B + 0
    xor     %r10, %r10              # k = 0

.Lk_loop:
    vbroadcastsd (%r11,%r10,8), %ymm12      # A[i][k]
    vmulpd  %ymm15, %ymm12, %ymm12          # s = alpha * A[i][k]

    xor     %rcx, %rcx              # j = 0
    test    %rbx, %rbx
    jz      .Lj4_pre

.Lj16:
    vmovupd (%rsi,%rcx,8),   %ymm0
    vmovupd 32(%rsi,%rcx,8), %ymm1
    vmovupd 64(%rsi,%rcx,8), %ymm2
    vmovupd 96(%rsi,%rcx,8), %ymm3
    vmovupd (%r15,%rcx,8),   %ymm4
    vmovupd 32(%r15,%rcx,8), %ymm5
    vmovupd 64(%r15,%rcx,8), %ymm6
    vmovupd 96(%r15,%rcx,8), %ymm7
    vfmadd231pd %ymm12, %ymm0, %ymm4
    vfmadd231pd %ymm12, %ymm1, %ymm5
    vfmadd231pd %ymm12, %ymm2, %ymm6
    vfmadd231pd %ymm12, %ymm3, %ymm7
    vmovupd %ymm4, (%r15,%rcx,8)
    vmovupd %ymm5, 32(%r15,%rcx,8)
    vmovupd %ymm6, 64(%r15,%rcx,8)
    vmovupd %ymm7, 96(%r15,%rcx,8)
    add     $16, %rcx
    cmp     %rbx, %rcx
    jb      .Lj16

.Lj4_pre:
    cmp     %rdx, %rcx
    jae     .Lj1_pre

.Lj4:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm4
    vfmadd231pd %ymm12, %ymm0, %ymm4
    vmovupd %ymm4, (%r15,%rcx,8)
    add     $4, %rcx
    cmp     %rdx, %rcx
    jb      .Lj4

.Lj1_pre:
    cmp     %r13, %rcx
    jae     .Lj_done

.Lj1:
    vmovsd  (%rsi,%rcx,8), %xmm0
    vmovsd  (%r15,%rcx,8), %xmm4
    vfmadd231sd %xmm12, %xmm0, %xmm4
    vmovsd  %xmm4, (%r15,%rcx,8)
    inc     %rcx
    cmp     %r13, %rcx
    jb      .Lj1

.Lj_done:
    lea     (%rsi,%r13,8), %rsi     # B row += nj
    inc     %r10
    cmp     %r14, %r10
    jb      .Lk_loop

    lea     (%r15,%r13,8), %r15     # C row += nj
    lea     (%r11,%r14,8), %r11     # A row += nk
    inc     %rax
    cmp     NI, %rax
    jb      .Li_loop

.Lfinish:
    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
