# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# returns xmm0 = sum(x[i]*y[i])

.globl dot
.type dot, @function

dot:
    xorpd   %xmm0, %xmm0        # scalar accumulator (used for remainder / small n)
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator 0
    vxorpd  %ymm2, %ymm2, %ymm2 # vector accumulator 1

    movq    %rdi, %rcx          # rcx = n
    xorq    %rax, %rax          # rax = index

    cmpq    $8, %rcx
    jl      .Ltail_setup

    movq    %rcx, %r8
    andq    $-8, %r8            # r8 = n rounded down to multiple of 8

.Lvec_loop:
    cmpq    %r8, %rax
    jge     .Lvec_done

    vmovupd (%rsi,%rax,8), %ymm3
    vmovupd 32(%rsi,%rax,8), %ymm4
    vmovupd (%rdx,%rax,8), %ymm5
    vmovupd 32(%rdx,%rax,8), %ymm6

    vmulpd  %ymm3, %ymm5, %ymm3
    vmulpd  %ymm4, %ymm6, %ymm4

    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    $8, %rax
    jmp     .Lvec_loop

.Lvec_done:
    vaddpd  %ymm2, %ymm1, %ymm1    # combine two accumulators into ymm1

    # horizontal sum of ymm1 (4 doubles) into xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Ltail_setup:
    vzeroupper

.Ltail_loop:
    cmpq    %rcx, %rax
    jge     .Ldone

    movsd   (%rsi,%rax,8), %xmm3
    movsd   (%rdx,%rax,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0

    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    ret

.size dot, .-dot
