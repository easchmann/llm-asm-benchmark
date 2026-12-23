# mm2.S — GNU assembler, AT&T syntax, x86-64 System V
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Stage 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
# Stage 2: D[i][j]  = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#
# Vectorized 4 doubles at a time along the contiguous j dimension
# (plain AVX / SSE-scalar instruction only: no FMA, no AVX-512).

    .text
    .p2align 4
    .globl mm2
    .type  mm2, @function
mm2:
    # Save callee-saved registers (48 bytes).
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp              # two spill slots: (%rsp) temp, 8(%rsp) ni

    # ---- argument delivery -------------------------------------------------
    # entry rsp: [rsp]=retaddr, 8=B, 16=C, 24=D  (offsets +64 after frame setup)
    mov    %rdi, %r15             # ni
    mov    %rdi, 8(%rsp)          # save ni for stage 2
    mov    %r9,  %r13             # A
    mov    %r8,  %r14             # tmp
    mov    72(%rsp), %rbx         # B   (stack arg 9)
    mov    80(%rsp), %rbp         # C   (stack arg 10)
    mov    88(%rsp), %r12         # D   (stack arg 11)

    # ymm15 = beta broadcast (used throughout stage 2)
    vmovsd %xmm1, (%rsp)
    vbroadcastsd (%rsp), %ymm15

    # Register map:
    #   r15 = ni (loop 1), rsi = nj, rdx = nk, rcx = nl
    #   r13 = A, r14 = tmp, rbx = B, rbp = C, r12 = D (bases)
    #   r10 = tmp row base, r11 = A row base (stage 1) / D row base (stage 2)
    #   xmm0 = alpha, xmm1 = beta (scalars), ymm15 = beta broadcast
    #   rax/rdi/r8/r9 = counters, limits, pointers; ymm2..ymm5 scratch

# =====================================================================
# STAGE 1: tmp = alpha * (A x B)
# =====================================================================
    mov    %r14, %r10             # tmp_row = tmp + 0
    mov    %r13, %r11             # A_row   = A   + 0
.Li1:
    # ---- zero the tmp row (vector part) ----
    mov    %r10, %r9
    mov    %rsi, %rdi
    shr    $2, %rdi               # floor(nj/4) blocked stores
    vxorps %ymm3, %ymm3, %ymm3
    test   %rdi, %rdi
    jz     .Lzsv_done
.Lzsv:
    vmovupd %ymm3, (%r9)
    add    $32, %r9
    dec    %rdi
    jnz    .Lzsv
.Lzsv_done:
    # ---- zero the tmp row (scalar tail) ----
    mov    %rsi, %rdi
    and    $3, %rdi
    jz     .Lzss_done
    vxorps %xmm4, %xmm4, %xmm4
.Lzss:
    vmovsd %xmm4, (%r9)
    add    $8, %r9
    dec    %rdi
    jnz    .Lzss
.Lzss_done:

    # ---- k loop ----
    mov    %rdx, %rax             # rax = nk
    mov    %rbx, %r9              # r9 = B row 0 base
.Lk1:
    # xmm2 = alpha * A[i][k], broadcast to ymm2 via the stack spill slot
    vmovsd (%r11), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsp)
    vbroadcastsd (%rsp), %ymm2

    mov    %rsi, %r8              # r8 = nj & -4  (vector limit)
    and    $-4, %r8
    xor    %rdi, %rdi             # rdi = j (in doubles)
.Lj1v:
    cmp    %r8, %rdi
    jae    .Lj1v_done
    vmovupd (%r10,%rdi,8), %ymm3     # tmp[i][j..j+3]
    vmovupd (%r9,%rdi,8),  %ymm4     # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Lj1v
.Lj1v_done:
    # scalar tail: j in [nj&-4, nj)
    lea    (%r9,%r8,8), %r9       # r9 = &B[k][nj&-4]
.Lj1t:
    cmp    %rsi, %rdi
    jae    .Lj1t_done
    vmovsd (%r10,%rdi,8), %xmm4     # tmp[i][j]
    vmovsd (%r9), %xmm5             # B[k][j]
    vmulsd %xmm2, %xmm5, %xmm5      # (alpha*A[i][k]) * B[k][j]
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r10,%rdi,8)
    add    $8, %r9
    inc    %rdi
    jmp    .Lj1t
.Lj1t_done:
    add    $8, %r11               # next A[i][k]
    # r9 already advanced to B row (k+1)
    dec    %rax
    jnz    .Lk1

    lea    (%r10,%rsi,8), %r10    # tmp_row += nj*8  (next i)
    dec    %r15
    jnz    .Li1

# =====================================================================
# STAGE 2: D = beta * D + tmp x C
# =====================================================================
    mov    %r14, %r10             # tmp_row = tmp + 0
    mov    %r12, %r11             # d_row   = D   + 0
    mov    8(%rsp), %r15          # restore ni
    mov    %rcx, %r8              # r8 = nl & -4 (vector limit)
    and    $-4, %r8
.Li2:
    xor    %rdi, %rdi             # rdi = j (in doubles)

    # ---- vector blocks: load D once, accumulate whole k range, store once ----
.Lj2v:
    cmp    %r8, %rdi
    jae    .Lj2v_done
    vmovupd (%r11,%rdi,8), %ymm0    # D[i][j..j+3] (input, read first)
    vmulpd %ymm15, %ymm0, %ymm0    # D *= beta
    mov    %rsi, %rax              # rax = nj
    mov    %r10, %r9               # r9 = &tmp[i][0]
    mov    %rbp, %rbx              # rbx = C row 0 base
.Lk2:
    vmovsd (%r9), %xmm2
    vmovsd %xmm2, (%rsp)
    vbroadcastsd (%rsp), %ymm2       # broadcast tmp[i][k]
    vmovupd (%rbx,%rdi,8), %ymm3     # C[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add    $8, %r9                  # next tmp element
    lea    (%rbx,%rcx,8), %rbx      # C row stride = nl*8
    dec    %rax
    jnz    .Lk2
    vmovupd %ymm0, (%r11,%rdi,8)     # store D[i][j..j+3]
    add    $4, %rdi
    jmp    .Lj2v
.Lj2v_done:

    # ---- scalar tail: j in [nl&-4, nl) ----
.Lj2t:
    cmp    %rcx, %rdi
    jae    .Li2done
    vmovsd (%r11,%rdi,8), %xmm2      # D[i][j]
    vmulsd %xmm1, %xmm2, %xmm2       # D *= beta
    mov    %rsi, %rax               # rax = nj
    mov    %r10, %r9                # r9 = &tmp[i][0]
    lea    (%rbp,%rdi,8), %rbx      # rbx = &C[0][j]
.Lk2t:
    vmovsd (%r9), %xmm3              # tmp[i][k]
    vmovsd (%rbx), %xmm4             # C[k][j]
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    add    $8, %r9
    lea    (%rbx,%rcx,8), %rbx      # C row stride = nl*8
    dec    %rax
    jnz    .Lk2t
    vmovsd %xmm2, (%r11,%rdi,8)
    inc    %rdi
    jmp    .Lj2t
.Li2done:
    lea    (%r10,%rsi,8), %r10      # tmp_row += nj*8  (next i)
    lea    (%r11,%rcx,8), %r11      # d_row   += nl*8  (next i)
    dec    %r15
    jnz    .Li2

    # ---- epilogue ----
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size mm2, .-mm2
