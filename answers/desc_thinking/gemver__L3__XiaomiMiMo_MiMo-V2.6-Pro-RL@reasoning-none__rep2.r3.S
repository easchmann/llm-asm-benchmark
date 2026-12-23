    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack: rbp(8) + 5 pushes(40) = 48 bytes used from entry rsp.
    # entry rsp mod 16 = 8. After push rbp: 0. After 5 pushes: 8 mod 16.
    # Need 0 mod 16 after allocating locals.
    subq    $24, %rsp           # rsp = entry-48-24+8 ... let's just compute:
    # Actually: entry_rsp mod 16 = 8.
    # push rbp -> rsp mod 16 = 0
    # 5 pushes -> rsp mod 16 = 8
    # subq 24 -> rsp mod 16 = 8-24 = -16 -> mod 16 = 0. Good.

    # Stack args relative to current rsp (after subq $24):
    # entry_rsp = rsp + 24 + 40 + 8 = rsp + 72
    # args start at entry_rsp + 8 = rsp + 80
    # w   at rsp+80
    # x   at rsp+88
    # y   at rsp+96
    # z   at rsp+104

    movq    80(%rsp), %rax
    movq    %rax, (%rsp)            # save w
    movq    88(%rsp), %rax
    movq    %rax, 8(%rsp)           # save x
    movq    96(%rsp), %rax
    movq    %rax, 16(%rsp)          # save y
    # z at 104(%rsp), use directly when needed

    movsd   %xmm0, %xmm8           # save alpha
    movsd   %xmm1, %xmm9           # save beta

    movq    %rdi, %r12             # n
    movq    %rsi, %r13             # A
    movq    %rdx, %r14             # u1
    movq    %rcx, %r15             # v1
    movq    %r8,  %rbx             # u2
    movq    %r9,  %r10             # v2

    # ============================================================
    # PHASE 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================

    cmpq    $0, %r12
    jle     .Lphase1_done

    cmpq    $4, %r12
    jl      .Lphase1_scalar_outer

.Lphase1_vec_outer:
    xorq    %r11, %r11
.Lphase1_vo_top:
    cmpq    %r12, %r11
    jge     .Lphase1_done

    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi    # A_row

    vbroadcastsd (%r14,%r11,8), %ymm8  # u1[i]
    vbroadcastsd (%rbx,%r11,8), %ymm9  # u2[i]

    xorq    %rdx, %rdx
.Lphase1_vj:
    movq    %r12, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lphase1_vj_tail

    vmovupd (%r15,%rdx,8), %ymm10    # v1[j..]
    vmovupd (%r10,%rdx,8), %ymm11    # v2[j..]
    vmulpd  %ymm8, %ymm10, %ymm10
    vmulpd  %ymm9, %ymm11, %ymm11
    vmovupd (%rsi,%rdx,8), %ymm12
    vaddpd  %ymm12, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm11, %ymm10
    vmovupd %ymm10, (%rsi,%rdx,8)
    addq    $4, %rdx
    jmp     .Lphase1_vj

.Lphase1_vj_tail:
    cmpq    %r12, %rdx
    jge     .Lphase1_vj_done
    vmovsd  (%r14,%r11,8), %xmm0    # u1[i] scalar
    vmovsd  (%rbx,%r11,8), %xmm1    # u2[i] scalar
.Lphase1_vt:
    cmpq    %r12, %rdx
    jge     .Lphase1_vj_done
    vmovsd  (%r15,%rdx,8), %xmm2    # v1[j]
    vmovsd  (%r10,%rdx,8), %xmm3    # v2[j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rsi,%rdx,8), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .Lphase1_vt

.Lphase1_vj_done:
    incq    %r11
    jmp     .Lphase1_vo_top

# Scalar fallback for n < 4
.Lphase1_scalar_outer:
    xorq    %r11, %r11
.Lphase1_so:
    cmpq    %r12, %r11
    jge     .Lphase1_done

    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi

    vmovsd  (%r14,%r11,8), %xmm0    # u1[i]
    vmovsd  (%rbx,%r11,8), %xmm1    # u2[i]

    xorq    %rdx, %rdx
.Lphase1_sj:
    cmpq    %r12, %rdx
    jge     .Lphase1_sn
    vmovsd  (%r15,%rdx,8), %xmm2
    vmovsd  (%r10,%rdx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rsi,%rdx,8), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .Lphase1_sj
.Lphase1_sn:
    incq    %r11
    jmp     .Lphase1_so

.Lphase1_done:

    # ============================================================
    # PHASE 2: x[j] += beta * sum_i A[i,j] * y[i] + z[j]
    # ============================================================

    movq    8(%rsp), %r8           # x
    movq    16(%rsp), %r9          # y

    # Accumulate beta * A^T * y into x row-by-row
    cmpq    $0, %r12
    jle     .Lphase2_z

    # Use xmm11 = beta scalar
    vmovsd  %xmm9, %xmm11

    movq    %r13, %rsi             # A row pointer
    xorq    %r11, %r11             # i = 0

.Lphase2_outer:
    cmpq    %r12, %r11
    jge     .Lphase2_z

    # multiplier = beta * y[i]
    vmovsd  (%r9,%r11,8), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0   # beta*y[i]

    # Check if n >= 4 for vector path
    cmpq    $4, %r12
    jl      .Lphase2_scalar_row

    vbroadcastsd %xmm0, %ymm14

    xorq    %rdx, %rdx
.Lphase2_vj:
    movq    %r12, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lphase2_vtail

    vmovupd (%rsi,%rdx,8), %ymm10
    vmulpd  %ymm14, %ymm10, %ymm10
    vmovupd (%r8,%rdx,8), %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vmovupd %ymm10, (%r8,%rdx,8)
    addq    $4, %rdx
    jmp     .Lphase2_vj

.Lphase2_vtail:
    cmpq    %r12, %rdx
    jge     .Lphase2_row_done
.Lphase2_vt:
    cmpq    %r12, %rdx
    jge     .Lphase2_row_done
    vmovsd  (%rsi,%rdx,8), %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10
    vmovsd  (%r8,%rdx,8), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lphase2_vt

.Lphase2_scalar_row:
    xorq    %rdx, %rdx
.Lphase2_sr:
    cmpq    %r12, %rdx
    jge     .Lphase2_row_done
    vmovsd  (%rsi,%rdx,8), %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10
    vmovsd  (%r8,%rdx,8), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lphase2_sr

.Lphase2_row_done:
    addq    %r12, %rsi
    incq    %r11
    jmp     .Lphase2_outer

.Lphase2_z:
    # x[j] += z[j]
    movq    8(%rsp), %r8           # x
    movq    104(%rsp), %r10        # z
    xorq    %rdx, %rdx

    cmpq    $4, %r12
    jl      .Lphase2_zs

.Lphase2_zv:
    movq    %r12, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lphase2_zv_tail

    vmovupd (%r8,%rdx,8), %ymm10
    vmovupd (%r10,%rdx,8), %ymm11
    vaddpd  %ymm10, %ymm11, %ymm10
    vmovupd %ymm10, (%r8,%rdx,8)
    addq    $4, %rdx
    jmp     .Lphase2_zv

.Lphase2_zv_tail:
    cmpq    %r12, %rdx
    jge     .Lphase3_start
.Lphase2_zt:
    cmpq    %r12, %rdx
    jge     .Lphase3_start
    vmovsd  (%r8,%rdx,8), %xmm10
    vmovsd  (%r10,%rdx,8), %xmm11
    vaddsd  %xmm10, %xmm11, %xmm10
    vmovsd  %xmm10, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lphase2_zt

.Lphase2_zs:
    cmpq    %r12, %rdx
    jge     .Lphase3_start
    vmovsd  (%r8,%rdx,8), %xmm10
    vmovsd  (%r10,%rdx,8), %xmm11
    vaddsd  %xmm10, %xmm11, %xmm10
    vmovsd  %xmm10, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lphase2_zs

.Lphase3_start:
    # ============================================================
    # PHASE 3: w[i] += alpha * sum_j A[i,j] * x[j]
    # ============================================================

    movq    (%rsp), %r8            # w
    movq    8(%rsp), %r9           # x

    vmovsd  %xmm8, %xmm11          # alpha scalar

    movq    %r13, %rsi             # A row pointer
    xorq    %r11, %r11             # i = 0

    cmpq    $0, %r12
    jle     .Lphase3_done

.Lphase3_outer:
    cmpq    %r12, %r11
    jge     .Lphase3_done

    # dot product: sum_j A[i,j] * x[j]
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %xmm15, %xmm15, %xmm15
    xorq    %rdx, %rdx

    cmpq    $4, %r12
    jl      .Lphase3_scalar

.Lphase3_vj:
    movq    %r12, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lphase3_vtail

    vmovupd (%rsi,%rdx,8), %ymm10
    vmovupd (%r9,%rdx,8), %ymm11
    vmulpd  %ymm10, %ymm11, %ymm10
    vaddpd  %ymm0, %ymm10, %ymm0
    addq    $4, %rdx
    jmp     .Lphase3_vj

.Lphase3_vtail:
    cmpq    %r12, %rdx
    jge     .Lphase3_reduce
.Lphase3_vt:
    cmpq    %r12, %rdx
    jge     .Lphase3_reduce
    vmovsd  (%rsi,%rdx,8), %xmm10
    vmovsd  (%r9,%rdx,8), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm15, %xmm10, %xmm15
    incq    %rdx
    jmp     .Lphase3_vt

.Lphase3_scalar:
    cmpq    %r12, %rdx
    jge     .Lphase3_reduce
    vmovsd  (%rsi,%rdx,8), %xmm10
    vmovsd  (%r9,%rdx,8), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm15, %xmm10, %xmm15
    incq    %rdx
    jmp     .Lphase3_scalar

.Lphase3_reduce:
    # Sum all lanes of ymm0
    vextractf128 $1, %ymm0, %xmm10
    vaddpd  %xmm0, %xmm10, %xmm10    # xmm10 = lower two sums
    vhaddpd %xmm10, %xmm10, %xmm10
    vaddsd  %xmm15, %xmm10, %xmm15   # total = scalar + all vec

    # w[i] += alpha * total
    vmulsd  %xmm11, %xmm15, %xmm15
    vmovsd  (%r8,%r11,8), %xmm10
    vaddsd  %xmm10, %xmm15, %xmm10
    vmovsd  %xmm10, (%r8,%r11,8)

    addq    %r12, %rsi
    incq    %r11
    jmp     .Lphase3_outer

.Lphase3_done:
    vzeroupper

    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
