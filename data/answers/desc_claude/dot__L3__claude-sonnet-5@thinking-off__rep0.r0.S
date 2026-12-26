.text
.globl dot
.type dot, @function

dot:
    xorpd   %xmm0, %xmm0        # scalar accumulator fallback
    vxorpd  %ymm0, %ymm0, %ymm0 # main accumulator (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1 # second accumulator (4 doubles)

    xorq    %rax, %rax          # index i = 0
    movq    %rdi, %rcx          # n
    cmpq    $8, %rcx
    jl      .Ltail_setup

    movq    %rcx, %r8
    andq    $-8, %r8            # r8 = n rounded down to multiple of 8

.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd 32(%rdx,%rax,8), %ymm5

    vfmadd231pd %ymm4, %ymm2, %ymm0
    vfmadd231pd %ymm5, %ymm3, %ymm1

    addq    $8, %rax
    cmpq    %r8, %rax
    jl      .Lloop8

    vaddpd  %ymm1, %ymm0, %ymm0

.Ltail_setup:
    # Horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail_loop:
    cmpq    %rcx, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm0
    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
