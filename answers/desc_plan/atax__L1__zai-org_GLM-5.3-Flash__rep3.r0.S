# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes:
#   y[0..n-1] = 0
#   for i in 0..m-1:
#     tmp[i] = sum_j A[i*n+j] * x[j]
#     for j in 0..n-1:
#       y[j] += A[i*n+j] * tmp[i]
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX (256-bit) only; no FMA, no AVX-512.

    .text
    .globl atax
    .p2align 4
atax:
    # Regs on entry:
    #   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    push    %rbx
    push    %r12
    push    %r13

    # Save bases / constants
    movq    %rsi, %r13          # r13 = n (element count)
    movq    %r8,  %rbx          # rbx = y base
    movq    %rcx, %r12          # r12 = x base

    # ---------------- Phase 0: zero y ----------------
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r8,  %rax          # r8 = y cursor
    movq    %r13, %rax          # rax = n
    shrq    $2, %rax            # rax = n / 4 (vector iterations)
.Lzero_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lzero_vec
    movq    %r13, %r10          # r10 = n
    andq    $3, %r10            # r10 = n % 4 (scalar tail iterations)
.Lzero_tail:
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %r10
    jnz     .Lzero_tail

    # ---------------- Outer loop over rows ----------------
    # rdi = m (loop counter), rdx = A base (advanced by 8*n per row),
    # r9 = tmp cursor.  rax holds n at this point (from shr); rdi still = m.
    # Restore rdi has not been touched; it is still m.
.Louter:
    # ---- Phase 1: tmp[i] = dot(row, x) ----
    movq    %rdx, %r11          # r11 = A row cursor
    movq    %r12, %rcx          # rcx = x cursor
    vpxor   %ymm0, %ymm0, %ymm0

    movq    %r13, %rax
    shrq    $2, %rax            # rax = n/4
.Ldot_vec:
    vmovupd (%r11), %ymm1      # A[i][j..j+3]
    vmovupd (%rcx), %ymm2      # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r11
    addq    $32, %rcx
    decq    %rax
    jnz     .Ldot_vec

    movq    %r13, %r10
    andq    $3, %r10            # r10 = n % 4
.Ldot_tail:
    vmovsd  (%r11), %xmm1      # A[i][j]
    vmovsd  (%rcx), %xmm2      # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r11
    addq    $8, %rcx
    decq    %r10
    jnz     .Ldot_tail

    # Horizontal reduction: ymm0 lanes -> scalar in xmm0 lane 0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Store tmp[i] and broadcast it
    vmovsd  %xmm0, (%r9)
    vbroadcastsd (%r9), %ymm3   # ymm3 = tmp[i] in all lanes
    addq    $8, %r9             # next tmp element

    # ---- Phase 2: y[j] += A[i][j] * tmp[i] ----
    movq    %rdx, %r11          # r11 = A row cursor (restart row)
    movq    %rbx, %r8           # r8 = y cursor (restart y)

    movq    %r13, %rax
    shrq    $2, %rax            # rax = n/4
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

    movq    %r13, %r10
    andq    $3, %r10            # r10 = n % 4
.Lupd_tail:
    vmovsd  (%r11), %xmm1      # A[i][j]
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r8),  %xmm2      # y[j]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    addq    $8, %r11
    addq    $8, %r8
    decq    %r10
    jnz     .Lupd_tail

    # Advance A to next row; loop m times
    leaq    (%rdx,%r13,8), %rdx
    decq    %rdi
    jnz     .Louter

    pop     %r13
    pop     %r12
    pop     %rbx
    ret
