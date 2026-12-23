# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[j] = 0                                     for j in [0,m)
#   for each row i in [0,n):
#       q[i] = sum_j A[i][j] * p[j]
#       s[j] += r[i] * A[i][j]                   for j in [0,m)
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses only AVX (256-bit) instructions, no FMA, no AVX-512.

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # System V args:
    #   rdi = m   rsi = n   rdx = A   rcx = s   r8 = q   r9 = p
    #   stack arg: r = 40(%rsp) after the four pushes
    movq    %rcx, %rbx              # rbx = s base (callee must reset each row)
    movq    %r9,  %r13              # r13 = p base (callee must reset each row)
    movq    40(%rsp), %r14          # r14 = r pointer (indexed by i)

    # ------------------------------------------------------------------
    # s[0..m-1] = 0
    # ------------------------------------------------------------------
    vpxor   %xmm4, %xmm4, %xmm4     # zeroes full ymm4
    movq    %rbx, %rcx              # rcx = s pointer
    movq    %rdi, %r10              # r10 = remaining count (m)
.Lzero_vec:
    cmpq    $4, %r10
    jl      .Lzero_tail
    vmovupd %ymm4, (%rcx)
    addq    $32, %rcx
    subq    $4, %r10
    jmp     .Lzero_vec
.Lzero_tail:
    testq   %r10, %r10
    jz      .Lrows
    movq    $0, (%rcx)              # store double 0.0
    addq    $8, %rcx
    subq    $1, %r10
    jmp     .Lzero_tail

    # ------------------------------------------------------------------
    # Row loop: for i = 0 .. n-1
    #   rsi = n (down counter), rdx = A row pointer, r8 = q pointer,
    #   r12 = i
    # ------------------------------------------------------------------
.Lrows:
    xorl    %r12d, %r12d
.Lrow_loop:
    # ymm1 = r[i] broadcast to all lanes (also usable as xmm1 low scalar)
    vbroadcastsd (%r14,%r12,8), %ymm1

    movq    %rdx, %rax              # rax = start of row i of A
    movq    %r13, %r9               # r9  = p pointer (reset from base)
    movq    %rbx, %rcx              # rcx = s pointer (reset from base)
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = dot-product accumulator
    movq    %rdi, %r11              # r11 = remaining j count (m)

    # --- vector main body: 4 doubles per iteration -------------------
.Linner:
    cmpq    $4, %r11
    jl      .Linner_tail
    vmovupd (%rax), %ymm2           # A[i][j..j+3]
    vmovupd (%r9),  %ymm3           # p[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm4     # A[i][j+k] * p[j+k]
    vaddpd  %ymm4, %ymm0, %ymm0     # accumulate dot product
    vmulpd  %ymm2, %ymm1, %ymm5     # r[i] * A[i][j+k]
    vmovupd (%rcx), %ymm6           # s[j..j+3]
    vaddpd  %ymm5, %ymm6, %ymm6     # s += r[i]*A[i][j]
    vmovupd %ymm6, (%rcx)
    addq    $32, %rax
    addq    $32, %r9
    addq    $32, %rcx
    subq    $4, %r11
    jmp     .Linner

    # --- scalar tail: 0..3 remaining elements ------------------------
.Linner_tail:
    testq   %r11, %r11
    jz      .Lrow_end
    vmovsd  (%rax), %xmm2           # A[i][j]
    vmovsd  (%r9),  %xmm3           # p[j]
    vmulsd  %xmm3, %xmm2, %xmm4     # A[i][j] * p[j]
    vaddsd  %xmm4, %xmm0, %xmm0     # accumulate dot product
    vmulsd  %xmm2, %xmm1, %xmm5     # r[i] * A[i][j]
    vmovsd  (%rcx), %xmm6           # s[j]
    vaddsd  %xmm5, %xmm6, %xmm6     # s[j] += r[i]*A[i][j]
    vmovsd  %xmm6, (%rcx)
    addq    $8, %rax
    addq    $8, %r9
    addq    $8, %rcx
    subq    $1, %r11
    jmp     .Linner_tail

    # --- finish row: horizontal sum -> q[i], next row ----------------
.Lrow_end:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [d2, d3]
    vaddpd  %xmm1, %xmm0, %xmm5     # xmm5 = [d0+d2, d1+d3]
    vhaddpd %xmm5, %xmm5, %xmm5     # xmm5 lane0 = total sum
    vmovsd  %xmm5, (%r8)            # q[i] = sum_j A[i][j]*p[j]
    addq    $8, %r8
    movq    %rax, %rdx              # advance rdx to start of next row
    addq    $1, %r12
    subq    $1, %rsi
    jnz     .Lrow_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   bicg, .-bicg
