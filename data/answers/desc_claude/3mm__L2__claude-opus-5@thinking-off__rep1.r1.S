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
# Frame layout: %rbx,%r12..%r15 are pushed right after %rbp, occupying
# -8(%rbp) .. -40(%rbp).  All scratch slots therefore start at -48(%rbp).
#
#   -48  L base        -56  R base       -64  Out base
#   -72  M             -80  K            -88  N
#   -96  ni  -104 nj  -112 nk  -120 nl  -128 nm
#   -136 E   -144 A   -152 B   -160 F   -168 C  -176 D  -184 G
#   -192 internal return target
# ---------------------------------------------------------------------
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                        # -8(%rbp)
    pushq   %r12                        # -16(%rbp)
    pushq   %r13                        # -24(%rbp)
    pushq   %r14                        # -32(%rbp)
    pushq   %r15                        # -40(%rbp)
    subq    $168, %rsp                  # scratch: -48(%rbp) .. -208(%rbp)

    movq    %rdi, -96(%rbp)             # ni
    movq    %rsi, -104(%rbp)            # nj
    movq    %rdx, -112(%rbp)            # nk
    movq    %rcx, -120(%rbp)            # nl
    movq    %r8,  -128(%rbp)            # nm
    movq    %r9,  -136(%rbp)            # E

    movq    16(%rbp), %rax
    movq    %rax, -144(%rbp)            # A
    movq    24(%rbp), %rax
    movq    %rax, -152(%rbp)            # B
    movq    32(%rbp), %rax
    movq    %rax, -160(%rbp)            # F
    movq    40(%rbp), %rax
    movq    %rax, -168(%rbp)            # C
    movq    48(%rbp), %rax
    movq    %rax, -176(%rbp)            # D
    movq    56(%rbp), %rax
    movq    %rax, -184(%rbp)            # G

    # ---------------- E = A * B  (M=ni, K=nk, N=nj) ----------------
    movq    -144(%rbp), %rdi
    movq    -152(%rbp), %rsi
    movq    -136(%rbp), %rdx
    movq    -96(%rbp),  %rcx
    movq    -112(%rbp), %r8
    movq    -104(%rbp), %r9
    leaq    .Lret1(%rip), %rax
    movq    %rax, -192(%rbp)
    jmp     .Lgemm
.Lret1:

    # ---------------- F = C * D  (M=nj, K=nm, N=nl) ----------------
    movq    -168(%rbp), %rdi
    movq    -176(%rbp), %rsi
    movq    -160(%rbp), %rdx
    movq    -104(%rbp), %rcx
    movq    -128(%rbp), %r8
    movq    -120(%rbp), %r9
    leaq    .Lret2(%rip), %rax
    movq    %rax, -192(%rbp)
    jmp     .Lgemm
.Lret2:

    # ---------------- G = E * F  (M=ni, K=nj, N=nl) ----------------
    movq    -136(%rbp), %rdi
    movq    -160(%rbp), %rsi
    movq    -184(%rbp), %rdx
    movq    -96(%rbp),  %rcx
    movq    -104(%rbp), %r8
    movq    -120(%rbp), %r9
    leaq    .Lret3(%rip), %rax
    movq    %rax, -192(%rbp)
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
# an indirect jmp through the frame slot -192(%rbp)).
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
    movq    %rdi, -48(%rbp)             # L base
    movq    %rsi, -56(%rbp)             # R base
    movq    %rdx, -64(%rbp)             # Out base
    movq    %rcx, -72(%rbp)             # M
    movq    %r8,  -80(%rbp)             # K
    movq    %r9,  -88(%rbp)             # N

    movq    %r9, %r14
    shlq    $3, %r14                    # N*8
    movq    %r8, %r15
    shlq    $3, %r15                    # K*8

    movq    %rdx, %r12                  # Out row pointer
    movq    %rdi, %r13                  # L   row pointer
    xorl    %ecx, %ecx                  # i = 0

    .p2align 4
.Li_loop:
    movq    -72(%rbp), %rax
    subq    %rcx, %rax                  # rows remaining
    cmpq    $2, %rax
    jl      .Li_single

# ======================= 2 rows at a time =======================
    xorl    %r10d, %r10d                # j = 0
    .p2align 4
.Lj2_loop:
    movq    -88(%rbp), %rax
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

    movq    -56(%rbp), %r11
    leaq    (%r11,%r10,8), %r11         # &R[0][j]
    movq    %r13, %rdi                  # &L[i][0]
    leaq    (%r13,%r15), %rsi           # &L[i+1][0]
    movq    -80(%rbp), %rbx             # k = K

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
    movq    -56(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    leaq    (%r13,%r15), %rsi
    movq    -80(%rbp), %rbx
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
    movq    -56(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    leaq    (%r13,%r15), %rsi
    movq    -80(%rbp), %rbx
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
    movq    -56(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    leaq    (%r13,%r15), %rsi
    movq    -80(%rbp), %rbx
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
    movq    -88(%rbp), %rax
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
    movq    -88(%rbp), %rax
    subq    %r10, %rax
    cmpq    $16, %rax
    jl      .Lj1_t8

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    -56(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    movq    -80(%rbp), %rbx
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
    movq    -56(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    movq    -80(%rbp), %rbx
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
    movq    -56(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    movq    -80(%rbp), %rbx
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
    movq    -56(%rbp), %r11
    leaq    (%r11,%r10,8), %r11
    movq    %r13, %rdi
    movq    -80(%rbp), %rbx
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
    movq    -88(%rbp), %rax
    subq    %r10, %rax
    jmp     .Lj1_t1

.Li1_next:
    addq    %r14, %r12
    addq    %r15, %r13
    incq    %rcx
    jmp     .Li_loop

.Lgemm_done:
    jmp     *-192(%rbp)

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
