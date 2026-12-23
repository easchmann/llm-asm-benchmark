    .text
    .globl  syrk
    .type   syrk, @function

#  void syrk(long n, long m, double alpha, double beta,
#            double *C, const double *A)
#
#  rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
#  Register use inside the loops:
#    rdi = n            rsi = m            rcx = A (base)
#    r13 = m*8 (A row stride in bytes)
#    r8  = i            r12 = i+1 (row length)
#    r9  = &C[i*n]      r10 = &A[i*m]
#    r11 = j            r14 = &C[i*n+j]    r15 = k
#    rbx = &A[j*m]      rax/rbp = scratch
#    xmm0 = alpha, xmm1 = beta, ymm15 = alpha bcast, ymm14 = beta bcast
#    ymm13 = accumulator, ymm2..ymm12 = scratch

syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15          # alpha in all lanes
    vbroadcastsd %xmm1, %ymm14          # beta  in all lanes

    movq    %rsi, %r13
    shlq    $3, %r13                    # m*8

    xorq    %r8, %r8                    # i = 0
    movq    %rdx, %r9                   # Crow = C
    movq    %rcx, %r10                  # Ai   = A

# ===================== row loop =====================
.Li_loop:
    leaq    1(%r8), %r12                # cnt = i+1

# ---- C[i][0..i] *= beta ----
    movq    %r9,  %rax
    movq    %r12, %rbx
.Lscale4:
    cmpq    $4, %rbx
    jl      .Lscale1
    vmovupd (%rax), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    subq    $4, %rbx
    jmp     .Lscale4
.Lscale1:
    testq   %rbx, %rbx
    jle     .Lscale_done
.Lscale1_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rbx
    jnz     .Lscale1_loop
.Lscale_done:

# ---- blocks of 4 consecutive j ----
    xorq    %r11, %r11                  # j = 0
.Ljb_loop:
    leaq    4(%r11), %rax
    cmpq    %r12, %rax                  # j+4 <= i+1 ?
    jg      .Ljtail

    leaq    (%r9,%r11,8), %r14          # &C[i][j]
    vmovupd (%r14), %ymm13              # acc = C[i][j..j+3]

    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    movq    %rax, %rbx                  # &A[j*m]

    xorq    %r15, %r15                  # k = 0
.Lk4:
    leaq    4(%r15), %rax
    cmpq    %rsi, %rax                  # k+4 <= m ?
    jg      .Lk1

    vmovupd (%r10,%r15,8), %ymm2        # A[i][k..k+3]
    vmulpd  %ymm15, %ymm2, %ymm2        # alpha * A[i][k..k+3]

    movq    %rbx, %rbp
    vmovupd (%rbp,%r15,8), %ymm3        # row j+0 : k..k+3
    addq    %r13, %rbp
    vmovupd (%rbp,%r15,8), %ymm4        # row j+1
    addq    %r13, %rbp
    vmovupd (%rbp,%r15,8), %ymm5        # row j+2
    addq    %r13, %rbp
    vmovupd (%rbp,%r15,8), %ymm6        # row j+3

    # 4x4 transpose -> ymm11,ymm12,ymm7,ymm8 hold column k0,k1,k2,k3
    vunpcklpd %ymm4, %ymm3, %ymm7
    vunpckhpd %ymm4, %ymm3, %ymm8
    vunpcklpd %ymm6, %ymm5, %ymm9
    vunpckhpd %ymm6, %ymm5, %ymm10
    vperm2f128 $0x20, %ymm9,  %ymm7, %ymm11
    vperm2f128 $0x20, %ymm10, %ymm8, %ymm12
    vperm2f128 $0x31, %ymm9,  %ymm7, %ymm7
    vperm2f128 $0x31, %ymm10, %ymm8, %ymm8

    vpermpd $0x00, %ymm2, %ymm3
    vmulpd  %ymm11, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm13, %ymm13

    vpermpd $0x55, %ymm2, %ymm4
    vmulpd  %ymm12, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm13, %ymm13

    vpermpd $0xAA, %ymm2, %ymm5
    vmulpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm13, %ymm13

    vpermpd $0xFF, %ymm2, %ymm6
    vmulpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm13, %ymm13

    addq    $4, %r15
    jmp     .Lk4

.Lk1:
    cmpq    %rsi, %r15
    jge     .Lk_done
.Lk1_loop:
    vmovsd  (%r10,%r15,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    movq    %rbx, %rbp
    vmovsd  (%rbp,%r15,8), %xmm3
    addq    %r13, %rbp
    vmovsd  (%rbp,%r15,8), %xmm4
    addq    %r13, %rbp
    vmovsd  (%rbp,%r15,8), %xmm5
    addq    %r13, %rbp
    vmovsd  (%rbp,%r15,8), %xmm6
    vunpcklpd %xmm4, %xmm3, %xmm3
    vunpcklpd %xmm6, %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm3, %ymm3

    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm13, %ymm13

    incq    %r15
    cmpq    %rsi, %r15
    jl      .Lk1_loop
.Lk_done:
    vmovupd %ymm13, (%r14)
    addq    $4, %r11
    jmp     .Ljb_loop

# ---- leftover j (at most 3), scalar ----
.Ljtail:
    cmpq    %r12, %r11
    jge     .Li_next
.Ljtail_loop:
    leaq    (%r9,%r11,8), %r14          # &C[i][j]
    vmovsd  (%r14), %xmm2               # acc

    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    movq    %rax, %rbx                  # &A[j*m]

    xorq    %r15, %r15
    cmpq    %rsi, %r15
    jge     .Ljt_store
.Ljt_k:
    vmovsd  (%r10,%r15,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3         # alpha * A[i][k]
    vmovsd  (%rbx,%r15,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3         # * A[j][k]
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r15
    cmpq    %rsi, %r15
    jl      .Ljt_k
.Ljt_store:
    vmovsd  %xmm2, (%r14)
    incq    %r11
    cmpq    %r12, %r11
    jl      .Ljtail_loop

.Li_next:
    incq    %r8
    leaq    (%r9,%rdi,8), %r9           # Crow += n*8
    addq    %r13, %r10                  # Ai   += m*8
    cmpq    %rdi, %r8
    jl      .Li_loop

    vzeroupper
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
