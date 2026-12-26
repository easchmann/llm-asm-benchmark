    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y, result in xmm0

dot:
    # Zero the four 4-lane accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # rax = byte offset 8*i
    xorl    %eax, %eax

    # rcx = floor(n/16) * 128   (bound for the 16-wide main loop)
    movq    %rdi, %rcx
    shrq    $4, %rcx
    shlq    $7, %rcx

    # r8 = floor(n/4) * 32      (bound for the 4-wide loop)
    movq    %rdi, %r8
    shrq    $2, %r8
    shlq    $5, %r8

    # r9 = n * 8                (bound for the scalar tail)
    leaq    (,%rdi,8), %r9

    # ---- Loop 1: 16 doubles (128 bytes) per iteration ----
.Lmain:
    cmpq    %rcx, %rax
    jae     .Lmain_done

    vmovupd (%rsi,%rax), %ymm4
    vmulpd  (%rdx,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax), %ymm4
    vmulpd  32(%rdx,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi,%rax), %ymm4
    vmulpd  64(%rdx,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi,%rax), %ymm4
    vmulpd  96(%rdx,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rax
    jmp     .Lmain
.Lmain_done:

    # ---- Loop 2: 4 doubles (32 bytes) per iteration, 0-3 times ----
.Lvec4:
    cmpq    %r8, %rax
    jae     .Lvec4_done

    vmovupd (%rsi,%rax), %ymm4
    vmulpd  (%rdx,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rax
    jmp     .Lvec4
.Lvec4_done:

    # ---- Merge the four accumulators ----
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # ---- Horizontal sum of ymm0's four lanes into xmm0 ----
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # ---- Loop 3: scalar tail, n % 4 elements (0-3 times) ----
.Ltail:
    cmpq    %r9, %rax
    jae     .Ltail_done

    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  (%rdx,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax
    jmp     .Ltail
.Ltail_done:

    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
