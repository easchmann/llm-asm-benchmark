# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# y[0..n-1] = 0
# for i in 0..m-1:
#   tmp[i] = sum_j A[i*n+j] * x[j]
#   for j in 0..n-1:
#     y[j] += A[i*n+j] * tmp[i]
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX (256-bit); no FMA, no AVX-512.

    .text
    .globl atax
    .p2align 4
atax:
    # Entry regs: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    push    %rbx
    push    %r12
    push    %r13

    movq    %rsi, %r13          # r13 = n
    movq    %r8,  %rbx          # rbx = y base
    movq    %rcx, %r12          # r12 = x base

    # ---------------- Phase 0: zero y ----------------
    vpxor   %ymm0, %ymm0, %ymm0
    # vector part: floor(n/4) 32-byte stores
    movq    %r13, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    je      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lzero_vec
.Lzero_tail:
    # scalar part: n%4 8-byte stores
    movq    %r13, %r10
    andq    $3, %r10
    testq   %r10, %r10
    je      .Lzero_done
.Lzero_sc:
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %r10
    jnz     .Lzero_sc
.Lzero_done:

    # Guard m (contract says m >= 1, but be safe)
    testq   %rdi, %rdi
    je      .Ldone

    # ---------------- Outer loop over rows ----------------
.Louter:
    # ---- Phase 1: tmp[i] = dot(row, x) ----
    movq    %rdx, %r11          # r11 = A row cursor
    movq    %r12, %rcx          # rcx = x cursor
    vpxor   %ymm0, %ymm0, %ymm0

    movq    %r13, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    je      .Ldot_tail
.Ldot_vec:
    vmovupd (%r11), %ymm1      # A[i][j..j+3]
    vmovupd (%rcx), %ymm2      # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r11
    addq    $32, %rcx
    decq    %rax
    jnz     .Ldot_vec
.Ldot_tail:
    movq    %r13, %r10
    andq    $3, %r10
    testq   %r10, %r10
    je      .Ldot_hred
.Ldot_sc:
    vmovsd  (%r11), %xmm1      # A[i][j]
    vmovsd  (%rcx), %xmm2      # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r11
    addq    $8, %rcx
    decq    %r10
    jnz     .Ldot_sc
.Ldot_hred:
    # Horizontal reduction: xmm0 lane0 = total sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Store tmp[i] and broadcast it into ymm3
    vmovsd  %xmm0, (%r9)
    vbroadcastsd (%r9), %ymm3
    addq    $8, %r9             # next tmp element

    # ---- Phase 2: y[j] += A[i][j] * tmp[i] ----
    movq    %rdx, %r11          # r11 = A row cursor (restart row)
    movq    %rbx, %r8           # r8 = y cursor (restart y)

    movq    %r13, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    je      .Lupd_tail
.Lupd_vec:
    vmovupd (%r11), %ymm1      # A[i][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r8),  %ymm2      # y[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq    $32, %r11
    addq    $32, %r8
    decq    %rax
    jnz     .Lupd_vec
.Lupd_tail:
    movq    %r13, %r10
    andq    $3, %r10
    testq   %r10, %r10
    je      .Lrow_done
.Lupd_sc:
    vmovsd  (%r11), %xmm1      # A[i][j]
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r8),  %xmm2      # y[j]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    addq    $8, %r11
    addq    $8, %r8
    decq    %r10
    jnz     .Lupd_sc
.Lrow_done:
    # Advance A to next row; loop m times
    leaq    (%rdx,%r13,8), %rdx
    decq    %rdi
    jnz     .Louter

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
