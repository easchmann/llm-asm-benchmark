    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
#   %rdi = n
#   %rsi = x
#   %rdx = y
#   returns sum in %xmm0

dot:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator A = 0
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator B = 0
    xorq    %rax, %rax              # i = 0
    movq    %rdi, %rcx
    andq    $-8, %rcx               # rcx = n rounded down to multiple of 8
    movq    %rdi, %r8
    andq    $-4, %r8                # r8  = n rounded down to multiple of 4

    # ---- main loop: 8 doubles per iteration ----
.Lloop8:
    cmpq    %rcx, %rax
    jae     .Ldone8
    vmovupd (%rsi,%rax,8), %ymm2    # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3    # y[i..i+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # A += x*y
    vmovupd 32(%rsi,%rax,8), %ymm4  # x[i+4..i+7]
    vmovupd 32(%rdx,%rax,8), %ymm5  # y[i+4..i+7]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1     # B += x*y
    addq    $8, %rax
    jmp     .Lloop8
.Ldone8:

    # ---- one-time 4-wide step (runs iff (n & 4) != 0) ----
    cmpq    %r8, %rax
    jae     .Ldone4
    vmovupd (%rsi,%rax,8), %ymm2    # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3    # y[i..i+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # A += x*y
    addq    $4, %rax
.Ldone4:

    # ---- horizontal reduction: ymm0/ymm1 -> xmm0 (low 64 bits) ----
    vaddpd  %ymm1, %ymm0, %ymm0     # fold B into A: 4 partial sums
    vextractf128 $1, %ymm0, %xmm1   # high two doubles
    vaddpd  %xmm1, %xmm0, %xmm0     # 2 partial sums
    vunpckhpd %xmm0, %xmm0, %xmm1   # high double of xmm0 -> low of xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # single partial sum in xmm0[63:0]

    # ---- scalar tail: n & 3 iterations ----
.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2    # x[i]
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     # s += x[i]*y[i]
    incq    %rax
    jmp     .Ltail
.Ldone:

    vzeroupper                      # avoid AVX->SSE transition penalty
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
