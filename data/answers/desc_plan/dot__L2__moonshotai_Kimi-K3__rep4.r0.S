    .text
    .p2align 4
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns the dot product in xmm0
dot:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator 0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator 1 = 0
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rcx
    andq    $-8, %rcx               # rcx = n & -8: bound for the 8-wide loop

# ---- main loop: 8 doubles per iteration (two 4-wide AVX blocks) ----
.Lmain_loop:
    cmpq    %rcx, %rax
    jae     .Lmain_done             # while (i < n & -8)
    vmovupd (%rsi,%rax,8), %ymm2    # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3    # y[i..i+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # acc0 += x*y
    vmovupd 32(%rsi,%rax,8), %ymm2  # x[i+4..i+7]
    vmovupd 32(%rdx,%rax,8), %ymm3  # y[i+4..i+7]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     # acc1 += x*y
    addq    $8, %rax
    jmp     .Lmain_loop
.Lmain_done:

# ---- conditional 4-wide step: runs iff (n & 4) != 0 ----
    testq   $4, %rdi
    je      .Lno_quad
    vmovupd (%rsi,%rax,8), %ymm2    # x[i..i+3] (in range: >= 4 elements remain)
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
.Lno_quad:

# ---- horizontal reduction of the two accumulators into xmm0 ----
    vaddpd  %ymm1, %ymm0, %ymm0     # merge accumulators
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high half
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [ lane0+lane2, lane1+lane3 ]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [ lane1+lane3, ... ]
    vaddsd  %xmm1, %xmm0, %xmm0     # total sum in low double of xmm0

# ---- scalar tail: remaining 0..3 elements ----
.Ltail_loop:
    cmpq    %rdi, %rax
    jae     .Ltail_done             # while (i < n)
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    jmp     .Ltail_loop
.Ltail_done:

    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
