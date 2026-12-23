    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G
#
#   E = A*B   (ni x nk) * (nk x nj)
#   F = C*D   (nj x nm) * (nm x nl)
#   G = E*F   (ni x nj) * (nj x nl)
#
# Frame layout (relative to %rbp):
#   -8   L base        -16  R base       -24  Out base
#   -32  M             -40  K            -48  N
#   -56  ni  -64 nj  -72 nk  -80 nl  -88 nm
#   -96  E   -104 A   -112 B  -120 F  -128 C  -136 D  -144 G
#   -152 internal return target
# ---------------------------------------------------------------------
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $168, %rsp

    movq    %rdi, -56(%rbp)             # ni
    movq    %rsi, -64(%rbp)             # nj
    movq    %rdx, -72(%rbp)             # nk
    movq    %rcx, -80(%rbp)             # nl
    movq    %r8,  -88(%rbp)             # nm
    movq    %r9,  -96(%rbp)             # E

    movq    16(%rbp), %rax
    movq    %rax, -104(%rbp)            # A
    movq    24(%rbp), %rax
    movq    %rax, -112(%rbp)            # B
    movq    32(%rbp), %rax
    movq    %rax, -120(%rbp)            # F
    movq    40(%rbp), %rax
    movq    %rax, -128(%rbp)            # C
    movq    48(%rbp), %rax
    movq    %rax, -136(%rbp)            # D
    movq    56(%rbp), %rax
    movq    %rax, -144(%rbp)            # G

    # ---------------- E = A * B  (M=ni, K=nk, N=nj) ----------------
    movq    -104(%rbp), %rdi
    movq    -112(%rbp), %rsi
    movq    -96(%rbp),  %rdx
    movq    -56(%rbp),  %rcx
    movq    -72(%rbp),  %r8
    movq    -64(%rbp),  %r9
    leaq    .Lret1(%rip), %rax
    movq    %rax, -152(%rbp)
    jmp     .Lgemm
.Lret1:

    # ---------------- F = C * D  (M=nj, K=nm, N=nl) ----------------
    movq    -128(%rbp), %rdi
    movq    -136(%rbp), %rsi
    movq    -120(%rbp), %rdx
    movq    -64(%rbp),  %rcx
    movq    -88(%rbp),  %r8
    movq    -80(%rbp),  %r9
    leaq    .Lret2(%rip), %rax
    movq    %rax, -152(%rbp)
    jmp     .Lgemm
.Lret2:

    # ---------------- G = E * F  (M=ni, K=nj, N=nl) ----------------
    movq    -96(%rbp),  %rdi
    movq    -120(%rbp), %rsi
    movq    -144(%rbp), %rdx
    movq    -56(%rbp),  %rcx
    movq    -64(%rbp),  %r8
    movq    -80(%rbp),  %r9
    leaq    .Lret3(%rip), %rax
    movq    %rax, -152(%rbp)
    jmp     .Lgemm
.Lret3:

    vzeroupper
    addq    $168, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# =====================================================================
# Internal matmul block (not a function: entered with jmp, leaves with
# an indirect jmp through the frame slot -152(%rbp)).
#
#   Out[M x N] = L[M x K] * R[K x N],  all row-major, Out overwritten.
#   %rdi = L, %rsi = R, %rdx = Out, %rcx = M, %r8 = K, %r9 = N
#
# Register use inside:
#   %r14 = N*8 (row stride of R and Out), %r15 = K*8 (row stride of L)
#   %r12 = &Out[i][0], %r13 = &L[i][0], %rcx = i, %r10 = j
#   %r11 = &R[k][j],   %rdi/%rsi = &L[i][k], &L[i+1][k], %rbx = k count
# =====================================================================
    .p2align 4
.Lgemm:
    movq    %rdi, -8(%rbp)
    movq    %rsi, -16(%rbp)
    movq    %rdx, -24(%rbp)
    movq    %rcx, -32(%rbp)
    movq    %r8,  -40(%rbp)
    movq    %r9,  -48(%rbp)

    movq    %r9, %r14
    shlq    $3, %r14                    # N*8
    movq    %r8, %r15
    shlq    $3, %r15                    # K*8

    movq    %rdx, %r12                  # Out row pointer
    movq    %rdi, %r13                  # L   row pointer
    xorl    %ecx, %ecx                  # i = 0

    .p2align 4
.Li_loop:
    movq    -32(%rbp), %rax
    subq    %rcx, %rax                  # rows remaining
    cmpq    $2, %rax
    jl      .Li_single

# ======================= 2 rows at a time =======================
    xorl    %r10d, %r10d                # j = 0
    .p2align 4
.Lj2_loop:
    movq    -48(%rbp), %rax
    subq    %r10, %rax                  # cols remaining
    cmpq    $16, %rax
    jl      .Lj2_t8

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11         # &R[0][j]
    movq    %r13, %rdi                  # &L[i][0]
    leaq    (%r13,%r15), %rsi           # &L[i+1][0]
    movq    -40(%rbp), %rbx             # k = K

    .p2align 4
.Lk2a:
    vbroadcastsd (%rdi), %ymm8
    vbroadcastsd (%rsi), %ymm9
    vmovupd (%r11), %ymm10
    vmovupd 32(%r11), %ymm11
    vmovupd 64(%r11), %ymm12
    vmovupd 96(%r11), %ymm13

    vmulpd  %ymm8, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm11, %ymm15
    vaddpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm12, %ymm14
    vaddpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm13, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3

    vmulpd  %ymm9, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm11, %ymm15
    vaddpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm9, %ymm12, %ymm14
    vaddpd  %ymm14, %ymm6, %ymm6
    vmulpd  %ymm9, %ymm13, %ymm15
    vaddpd  %ymm15, %ymm7, %ymm7

    addq    $8, %rdi
    addq    $8, %rsi
    addq    %r14, %r11
    decq    %rbx
    jnz     .Lk2a

    leaq    (%r12,%r10,8), %rax
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    addq    %r14, %rax
    vmovupd %ymm4, (%rax)
    vmovupd %ymm5, 32(%rax)
    vmovupd %ymm6, 64(%rax)
    vmovupd %ymm7, 96(%rax)

    addq    $16, %r10
    jmp     .Lj2_loop

# ---- 2 x 8 ----
.Lj2_t8:
    cmpq    $8, %rax
    jl      .Lj2_t4
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    leaq    (%r13,%r15), %rsi
    movq    -40(%rbp), %rbx
    .p2align 4
.Lk2b:
    vbroadcastsd (%rdi), %ymm8
    vbroadcastsd (%rsi), %ymm9
    vmovupd (%r11), %ymm10
    vmovupd 32(%r11), %ymm11
    vmulpd  %ymm8, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm11, %ymm15
    vaddpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm9, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm11, %ymm15
    vaddpd  %ymm15, %ymm5, %ymm5
    addq    $8, %rdi
    addq    $8, %rsi
    addq    %r14, %r11
    decq    %rbx
    jnz     .Lk2b
    leaq    (%r12,%r10,8), %rax
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    addq    %r14, %rax
    vmovupd %ymm4, (%rax)
    vmovupd %ymm5, 32(%rax)
    addq    $8, %r10
    jmp     .Lj2_loop

# ---- 2 x 4 ----
.Lj2_t4:
    cmpq    $4, %rax
    jl      .Lj2_t1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm4, %ymm4, %ymm4
    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    leaq    (%r13,%r15), %rsi
    movq    -40(%rbp), %rbx
    .p2align 4
.Lk2c:
    vbroadcastsd (%rdi), %ymm8
    vbroadcastsd (%rsi), %ymm9
    vmovupd (%r11), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm10, %ymm15
    vaddpd  %ymm15, %ymm4, %ymm4
    addq    $8, %rdi
    addq    $8, %rsi
    addq    %r14, %r11
    decq    %rbx
    jnz     .Lk2c
    leaq    (%r12,%r10,8), %rax
    vmovupd %ymm0, (%rax)
    addq    %r14, %rax
    vmovupd %ymm4, (%rax)
    addq    $4, %r10
    jmp     .Lj2_loop

# ---- 2 x 1 ----
    .p2align 4
.Lj2_t1:
    testq   %rax, %rax
    jle     .Li2_next
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm4, %xmm4, %xmm4
    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    leaq    (%r13,%r15), %rsi
    movq    -40(%rbp), %rbx
.Lk2d:
    vmovsd  (%r11), %xmm10
    vmovsd  (%rdi), %xmm8
    vmovsd  (%rsi), %xmm9
    vmulsd  %xmm10, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4
    addq    $8, %rdi
    addq    $8, %rsi
    addq    %r14, %r11
    decq    %rbx
    jnz     .Lk2d
    leaq    (%r12,%r10,8), %rax
    vmovsd  %xmm0, (%rax)
    addq    %r14, %rax
    vmovsd  %xmm4, (%rax)
    incq    %r10
    movq    -48(%rbp), %rax
    subq    %r10, %rax
    jmp     .Lj2_t1

.Li2_next:
    leaq    (%r12,%r14,2), %r12
    leaq    (%r13,%r15,2), %r13
    addq    $2, %rcx
    jmp     .Li_loop

# ======================= single row =======================
.Li_single:
    testq   %rax, %rax
    jle     .Lgemm_done

    xorl    %r10d, %r10d
    .p2align 4
.Lj1_loop:
    movq    -48(%rbp), %rax
    subq    %r10, %rax
    cmpq    $16, %rax
    jl      .Lj1_t8

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    movq    -40(%rbp), %rbx
    .p2align 4
.Lk1a:
    vbroadcastsd (%rdi), %ymm8
    vmulpd  (%r11), %ymm8, %ymm10
    vaddpd  %ymm10, %ymm0, %ymm0
    vmulpd  32(%r11), %ymm8, %ymm11
    vaddpd  %ymm11, %ymm1, %ymm1
    vmulpd  64(%r11), %ymm8, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2
    vmulpd  96(%r11), %ymm8, %ymm13
    vaddpd  %ymm13, %ymm3, %ymm3
    addq    $8, %rdi
    addq    %r14, %r11
    decq    %rbx
    jnz     .Lk1a
    leaq    (%r12,%r10,8), %rax
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    addq    $16, %r10
    jmp     .Lj1_loop

.Lj1_t8:
    cmpq    $8, %rax
    jl      .Lj1_t4
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    movq    -40(%rbp), %rbx
    .p2align 4
.Lk1b:
    vbroadcastsd (%rdi), %ymm8
    vmulpd  (%r11), %ymm8, %ymm10
    vaddpd  %ymm10, %ymm0, %ymm0
    vmulpd  32(%r11), %ymm8, %ymm11
    vaddpd  %ymm11, %ymm1, %ymm1
    addq    $8, %rdi
    addq    %r14, %r11
    decq    %rbx
    jnz     .Lk1b
    leaq    (%r12,%r10,8), %rax
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    addq    $8, %r10
    jmp     .Lj1_loop

.Lj1_t4:
    cmpq    $4, %rax
    jl      .Lj1_t1
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    movq    -40(%rbp), %rbx
    .p2align 4
.Lk1c:
    vbroadcastsd (%rdi), %ymm8
    vmulpd  (%r11), %ymm8, %ymm10
    vaddpd  %ymm10, %ymm0, %ymm0
    addq    $8, %rdi
    addq    %r14, %r11
    decq    %rbx
    jnz     .Lk1c
    leaq    (%r12,%r10,8), %rax
    vmovupd %ymm0, (%rax)
    addq    $4, %r10
    jmp     .Lj1_loop

    .p2align 4
.Lj1_t1:
    testq   %rax, %rax
    jle     .Li1_next
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    movq    -40(%rbp), %rbx
.Lk1d:
    vmovsd  (%rdi), %xmm8
    vmulsd  (%r11), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    addq    $8, %rdi
    addq    %r14, %r11
    decq    %rbx
    jnz     .Lk1d
    leaq    (%r12,%r10,8), %rax
    vmovsd  %xmm0, (%rax)
    incq    %r10
    movq    -48(%rbp), %rax
    subq    %r10, %rax
    jmp     .Lj1_t1

.Li1_next:
    addq    %r14, %r12
    addq    %r15, %r13
    incq    %rcx
    jmp     .Li_loop

.Lgemm_done:
    jmp     *-152(%rbp)

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
