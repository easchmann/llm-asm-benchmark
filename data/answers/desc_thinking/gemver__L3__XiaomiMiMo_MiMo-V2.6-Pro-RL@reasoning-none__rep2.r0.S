    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 ABI args:
#   rdi     = n
#   xmm0    = alpha
#   xmm1    = beta
#   rsi     = A
#   rdx     = u1
#   rcx     = v1
#   r8      = u2
#   r9      = v2
#   stack   = w, x, y, z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Align stack to 16 bytes and allocate scratch:
    # saved: 5 pushes = 40 bytes + push rbp = 48 bytes from original rsp.
    # original rsp was 8-aligned (after call).
    # push rbp: rsp%16 == 8 (since before call was 0-aligned stack)
    # Actually: upon entry rsp = (call site's rsp - 8), typically 8 mod 16.
    # After push rbp: rsp = 8-8 = 0 mod 16. After 5 more pushes: 8 mod 16.
    # sub 72 to reach: 8 - 72 = -64 = 0 mod 16? 72 mod 16 = 8. Yes.
    subq    $72, %rsp

    # scratch area at [rsp ...]:
    #   0-7   alpha (saved)
    #   8-15  beta (saved)
    #   16-23 v2 pointer
    #   24-31 w pointer
    #   32-39 x pointer
    #   40-47 y pointer
    #   48-55 z pointer
    #   56-71 unused / padding

    # Save scalar args
    movsd   %xmm0, (%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    # Stack args relative to current rsp:
    # rbp was set from post-push-initial rsp (rsp at entry, minus push rbp).
    # After entry rsp = R; push rbp rsp = R-8 = rbp; then 5 pushes rsp = R-48;
    # then sub $72 rsp = R-120.
    # Return address is at R -> offset 120 from current rsp.
    # Stack args: w at R+8 -> 128; x at 136; y at 144; z at 152.

    movq    %r9, 16(%rsp)       # v2
    movq    128(%rsp), %rax
    movq    %rax, 24(%rsp)      # w
    movq    136(%rsp), %rax
    movq    %rax, 32(%rsp)      # x
    movq    144(%rsp), %rax
    movq    %rax, 40(%rsp)      # y
    movq    152(%rsp), %rax
    movq    %rax, 48(%rsp)      # z

    # Now save array pointers in scratch too + registers
    # Registers available:
    #   rdi = n  -> use rsp+56 to keep n across phases? We'll just keep n in r12.
    #   rsi = A
    #   rdx = u1
    #   rcx = v1
    #   r8  = u2
    #   r12 = n
    #   r13 = A
    #   r14 = u1
    #   r15 = v1
    #   rbx = u2
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx

    # Also keep v2 loaded to a register? It's at 16(%rsp); we'll load on demand.
    # But for vectorized inner loop we need both v1[j] and v2[j]; r15 = v1, v2 ptr at 16(%rsp).

    # ============================================================
    # PHASE 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================

    # Pointer to v2 for inner loop
    movq    16(%rsp), %r10          # r10 = v2 pointer

    movq    %r12, %rdi              # i = n
    testq   %rdi, %rdi
    jle     .Lphase1_done

.Lphase1_outer:
    decq    %rdi                    # i = n-1 down to 0
    jl      .Lphase1_done

    # row pointer
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %rsi   # A_row

    # broadcast scalars
    vmovsd  (%r14, %rdi, 8), %xmm1  # u1[i]
    vmovsd  (%rbx, %rdi, 8), %xmm2  # u2[i]

    xorq    %rdx, %rdx              # j = 0

    cmpq    $4, %r12
    jl      .Lphase1_scalar

.Lphase1_vec:
    vbroadcastsd %xmm1, %ymm8
    vbroadcastsd %xmm2, %ymm9

    # up to 4 vectors at a time? Just one vector at a time is fine.
.Lphase1_vec_loop:
    vmovupd (%rsi, %rdx, 8), %ymm10
    vmovupd (%r15, %rdx, 8), %ymm11
    vmovupd (%r10, %rdx, 8), %ymm12
    vmulpd  %ymm8, %ymm11, %ymm11
    vmulpd  %ymm9, %ymm12, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm12
    vaddpd  %ymm10, %ymm12, %ymm10
    vmovupd %ymm10, (%rsi, %rdx, 8)

    addq    $4, %rdx
    leaq    4(%rdx), %rax
    cmpq    %r12, %rax
    jle     .Lphase1_vec_loop

    cmpq    %r12, %rdx
    jge     .Lphase1_next_row

.Lphase1_scalar:
    cmpq    %r12, %rdx
    jge     .Lphase1_next_row

    vmovsd  (%rsi, %rdx, 8), %xmm10
    vmovsd  (%r15, %rdx, 8), %xmm11
    vmovsd  (%r10, %rdx, 8), %xmm12
    vmulsd  %xmm1, %xmm11, %xmm11
    vmulsd  %xmm2, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vaddsd  %xmm10, %xmm12, %xmm10
    vmovsd  %xmm10, (%rsi, %rdx, 8)

    incq    %rdx
    jmp     .Lphase1_scalar

.Lphase1_next_row:
    jmp     .Lphase1_outer

.Lphase1_done:

    # ============================================================
    # PHASE 2: x[j] += beta * sum_i A[i,j] * y[i]  +  z[j]
    # A is i x j row-major => A[i,j] = A[i*n + j]
    # We iterate i from 0..n-1, doing x[j] += beta*A[i,j]*y[i] for all j.
    # Then add z[j].
    # ============================================================

    movq    32(%rsp), %r8            # x
    movq    40(%rsp), %r9            # y
    movq    48(%rsp), %r10           # z
    movq    %r13, %rsi               # A

    # First, x += z (may as well do it here; but we need beta applied to A*y).
    # We'll do: x[j] += z[j] first (scalar or vector), then add beta*A*y.
    # To avoid repeated loads, we can merge. Simple: x += beta*A*y then += z.

    # Load beta
    vmovsd  8(%rsp), %xmm11

    # Broadcast beta
    vbroadcastsd %xmm11, %ymm12

    movq    %r12, %rdi               # i
    xorq    %rdx, %rdx               # i = 0
    movq    %r12, %r11

    testq   %r11, %r11
    jle     .Lphase2_skip

.Lphase2_outer:
    # i-th row of A is at rsi + i*n*8
    vmovsd  (%r9, %rdx, 8), %xmm13   # y[i]
    vbroadcastsd %xmm13, %ymm13

    # Vector loop over j
    xorq    %rcx, %rcx

    cmpq    $4, %r12
    jl      .Lphase2_scalar

.Lphase2_vec_loop:
    vmovupd (%rsi, %rcx, 8), %ymm14
    vmulpd  %ymm13, %ymm14, %ymm14
    # Load x[j..j+3] vector — use unaligned for safety, same for store
    vmovupd (%r8, %rcx, 8), %ymm15
    # Multiply by beta before adding
    vmulpd  %ymm12, %ymm14, %ymm14
    vaddpd  %ymm15, %ymm14, %ymm15
    vmovupd %ymm15, (%r8, %rcx, 8)

    addq    $4, %rcx
    leaq    4(%rcx), %rax
    cmpq    %r12, %rax
    jle     .Lphase2_vec_loop

    cmpq    %r12, %rcx
    jge     .Lphase2_next

.Lphase2_scalar:
    cmpq    %r12, %rcx
    jge     .Lphase2_next

    vmovsd  (%rsi, %rcx, 8), %xmm14
    vmulsd  %xmm13, %xmm14, %xmm14   # scalar
    # xmm13 low = y[i]
    vmulsd  %xmm11, %xmm14, %xmm14
    vmovsd  (%r8, %rcx, 8), %xmm15
    vaddsd  %xmm15, %xmm14, %xmm15
    vmovsd  %xmm15, (%r8, %rcx, 8)

    incq    %rcx
    jmp     .Lphase2_scalar

.Lphase2_next:
    addq    %r12, %rsi              # advance A row
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lphase2_outer

.Lphase2_skip:
    # Now add z to x in place
    movq    32(%rsp), %r8            # x
    movq    48(%rsp), %r10           # z
    xorq    %rcx, %rcx

    cmpq    $4, %r12
    jl      .Lphase2_z_scalar

.Lphase2_z_vec:
    vmovupd (%r8, %rcx, 8), %ymm1
    vmovupd (%r10, %rcx, 8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r8, %rcx, 8)

    addq    $4, %rcx
    leaq    4(%rcx), %rax
    cmpq    %r12, %rax
    jle     .Lphase2_z_vec

    cmpq    %r12, %rcx
    jge     .Lphase3_start

.Lphase2_z_scalar:
    cmpq    %r12, %rcx
    jge     .Lphase3_start

    vmovsd  (%r8, %rcx, 8), %xmm1
    vmovsd  (%r10, %rcx, 8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%r8, %rcx, 8)

    incq    %rcx
    jmp     .Lphase2_z_scalar

.Lphase3_start:
    # ============================================================
    # PHASE 3: w[i] += alpha * sum_j A[i,j] * x[j]
    # A row i spans A[i*n + 0..n-1]
    # ============================================================

    movq    24(%rsp), %r8            # w
    movq    32(%rsp), %r9            # x
    movq    %r13, %rsi               # A
    vmovsd  (%rsp), %xmm11           # alpha
    vbroadcastsd %xmm11, %ymm12

    metro:
    xorq    %rdx, %rdx               # i = 0

.Lphase3_outer:
    # inner sum over j
    vxorpd  %ymm0, %ymm0, %ymm0      # acc = 0
    vxorpd  %xmm15, %xmm15, %xmm15   # scalar acc

    xorq    %rcx, %rcx
    cmpq    $4, %r12
    jl      .Lphase3_scalar

.Lphase3_vec_loop:
    vmovupd (%rsi, %rcx, 8), %ymm14
    vmovupd (%r9, %rcx, 8), %ymm13
    vmulpd  %ymm14, %ymm13, %ymm14
    vaddpd  %ymm0, %ymm14, %ymm0

    addq    $4, %rcx
    leaq    4(%rcx), %rax
    cmpq    %r12, %rax
    jle     .Lphase3_vec_loop

    cmpq    %r12, %rcx
    jge     .Lphase3_reduce

.Lphase3_scalar:
    cmpq    %r12, %rcx
    jge     .Lphase3_reduce

    vmovsd  (%rsi, %rcx, 8), %xmm14
    vmovsd  (%r9, %rcx, 8), %xmm13
    vmulsd  %xmm14, %xmm13, %xmm14
    vaddsd  %xmm15, %xmm14, %xmm15

    incq    %rcx
    jmp     .Lphase3_scalar

.Lphase3_reduce:
    # Horizontal sum of ymm0 plus scalar xmm15
    vhaddpd %ymm0, %ymm0, %ymm0      # [a0+a1, a2+a3, a0+a1, a2+a3]
    vextractf128 $1, %ymm0, %xmm1    # take high 128
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm15, %xmm0, %xmm0     # total sum

    # w[i] += alpha * total
    vmulsd  %xmm11, %xmm0, %xmm0
    vmovsd  (%r8, %rdx, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm1
    vmovsd  %xmm1, (%r8, %rdx, 8)

    addq    %r12, %rsi              # advance A row
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lphase3_outer

    # ============================================================
    # Done. Restore and return.
    # ============================================================
    vzeroupper

    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
