    .text
    .globl  mm3
    .type   mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Register args:  rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
# Stack args:     16(%rbp)=A  24(%rbp)=B  32(%rbp)=F
#                 40(%rbp)=C  48(%rbp)=D  56(%rbp)=G
#
# Locals:         -48(%rbp)=nj&~3  -56(%rbp)=nl&~3
#
# Computes E = A*B, F = C*D, G = E*F using ikj loop order with
# 4-wide AVX inner loops plus scalar remainder handling.

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    movq    %rsi, %rax
    andq    $-4, %rax
    movq    %rax, -48(%rbp)        # nj4 = nj & ~3
    movq    %rcx, %rax
    andq    $-4, %rax
    movq    %rax, -56(%rbp)        # nl4 = nl & ~3

/* ---------------- E = A * B ---------------- */
    movq    16(%rbp), %r11         # r11 = A
    movq    24(%rbp), %r10         # r10 = B
    xorq    %rbx, %rbx             # i = 0
.L1_i:
    cmpq    %rdi, %rbx
    jge     .L1_done
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r9,%rax,8), %r14     # r14 = &E[i*nj]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r13, %r13             # j = 0: zero E row
.L1_z4:
    cmpq    -48(%rbp), %r13
    jge     .L1_z4d
    vmovupd %ymm0, (%r14,%r13,8)
    addq    $4, %r13
    jmp     .L1_z4
.L1_z4d:
.L1_z1:
    cmpq    %rsi, %r13
    jge     .L1_z1d
    vmovsd  %xmm0, (%r14,%r13,8)
    incq    %r13
    jmp     .L1_z1
.L1_z1d:
    movq    %rbx, %rax
    imulq   %rdx, %rax
    leaq    (%r11,%rax,8), %r15    # r15 = &A[i*nk]
    xorq    %r12, %r12             # k = 0
.L1_k:
    cmpq    %rdx, %r12
    jge     .L1_kd
    vbroadcastsd (%r15,%r12,8), %ymm1   # a = A[i*nk+k]
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %rax    # rax = &B[k*nj]
    xorq    %r13, %r13             # j = 0
.L1_j4:
    cmpq    -48(%rbp), %r13
    jge     .L1_j4d
    vmovupd (%rax,%r13,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r14,%r13,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r13,8)
    addq    $4, %r13
    jmp     .L1_j4
.L1_j4d:
.L1_j1:
    cmpq    %rsi, %r13
    jge     .L1_j1d
    vmovsd  (%rax,%r13,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r14,%r13,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r13,8)
    incq    %r13
    jmp     .L1_j1
.L1_j1d:
    incq    %r12
    jmp     .L1_k
.L1_kd:
    incq    %rbx
    jmp     .L1_i
.L1_done:

/* ---------------- F = C * D ---------------- */
    movq    32(%rbp), %r11         # r11 = F
    movq    40(%rbp), %r10         # r10 = C
    movq    48(%rbp), %rdx         # rdx = D (nk dead now)
    xorq    %rbx, %rbx             # i = 0
.L2_i:
    cmpq    %rsi, %rbx
    jge     .L2_done
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r11,%rax,8), %r14    # r14 = &F[i*nl]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r13, %r13             # j = 0: zero F row
.L2_z4:
    cmpq    -56(%rbp), %r13
    jge     .L2_z4d
    vmovupd %ymm0, (%r14,%r13,8)
    addq    $4, %r13
    jmp     .L2_z4
.L2_z4d:
.L2_z1:
    cmpq    %rcx, %r13
    jge     .L2_z1d
    vmovsd  %xmm0, (%r14,%r13,8)
    incq    %r13
    jmp     .L2_z1
.L2_z1d:
    movq    %rbx, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %r15    # r15 = &C[i*nm]
    xorq    %r12, %r12             # k = 0
.L2_k:
    cmpq    %r8, %r12
    jge     .L2_kd
    vbroadcastsd (%r15,%r12,8), %ymm1   # c = C[i*nm+k]
    movq    %r12, %rax
    imulq   %rcx, %rax
    leaq    (%rdx,%rax,8), %rax    # rax = &D[k*nl]
    xorq    %r13, %r13             # j = 0
.L2_j4:
    cmpq    -56(%rbp), %r13
    jge     .L2_j4d
    vmovupd (%rax,%r13,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r14,%r13,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r13,8)
    addq    $4, %r13
    jmp     .L2_j4
.L2_j4d:
.L2_j1:
    cmpq    %rcx, %r13
    jge     .L2_j1d
    vmovsd  (%rax,%r13,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r14,%r13,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r13,8)
    incq    %r13
    jmp     .L2_j1
.L2_j1d:
    incq    %r12
    jmp     .L2_k
.L2_kd:
    incq    %rbx
    jmp     .L2_i
.L2_done:

/* ---------------- G = E * F ---------------- */
    movq    32(%rbp), %r10         # r10 = F
    movq    56(%rbp), %r11         # r11 = G
    xorq    %rbx, %rbx             # i = 0
.L3_i:
    cmpq    %rdi, %rbx
    jge     .L3_done
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r11,%rax,8), %r14    # r14 = &G[i*nl]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r13, %r13             # j = 0: zero G row
.L3_z4:
    cmpq    -56(%rbp), %r13
    jge     .L3_z4d
    vmovupd %ymm0, (%r14,%r13,8)
    addq    $4, %r13
    jmp     .L3_z4
.L3_z4d:
.L3_z1:
    cmpq    %rcx, %r13
    jge     .L3_z1d
    vmovsd  %xmm0, (%r14,%r13,8)
    incq    %r13
    jmp     .L3_z1
.L3_z1d:
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r9,%rax,8), %r15     # r15 = &E[i*nj]
    xorq    %r12, %r12             # k = 0
.L3_k:
    cmpq    %rsi, %r12
    jge     .L3_kd
    vbroadcastsd (%r15,%r12,8), %ymm1   # e = E[i*nj+k]
    movq    %r12, %rax
    imulq   %rcx, %rax
    leaq    (%r10,%rax,8), %rax    # rax = &F[k*nl]
    xorq    %r13, %r13             # j = 0
.L3_j4:
    cmpq    -56(%rbp), %r13
    jge     .L3_j4d
    vmovupd (%rax,%r13,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r14,%r13,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r13,8)
    addq    $4, %r13
    jmp     .L3_j4
.L3_j4d:
.L3_j1:
    cmpq    %rcx, %r13
    jge     .L3_j1d
    vmovsd  (%rax,%r13,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r14,%r13,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r13,8)
    incq    %r13
    jmp     .L3_j1
.L3_j1d:
    incq    %r12
    jmp     .L3_k
.L3_kd:
    incq    %rbx
    jmp     .L3_i
.L3_done:

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
