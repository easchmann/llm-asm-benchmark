# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# returns xmm0

.globl dot
.type dot, @function

dot:
    vxorpd  %ymm0, %ymm0, %ymm0      # accumulator 0 (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1      # accumulator 1 (4 doubles)
    xorq    %rcx, %rcx               # index i = 0

    movq    %rdi, %rax
    andq    $-8, %rax                # rax = n rounded down to multiple of 8
    cmpq    $8, %rdi
    jl      .Ltail_setup

.Lmain_loop:
    cmpq    %rax, %rcx
    jge     .Ltail_setup

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd 32(%rsi,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5

    vfmadd231pd %ymm2, %ymm4, %ymm0
    vfmadd231pd %ymm3, %ymm5, %ymm1

    addq    $8, %rcx
    jmp     .Lmain_loop

.Ltail_setup:
    vaddpd  %ymm1, %ymm0, %ymm0      # combine accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = sum

.Ltail_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
