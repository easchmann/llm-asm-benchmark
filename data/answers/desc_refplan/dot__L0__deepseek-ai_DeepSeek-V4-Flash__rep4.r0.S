.globl dot
dot:
    xorl    %ecx, %ecx          # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n & ~3 (number of elements for vector loop)

    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator = 0.0

    testq   %rax, %rax
    je      .L_reduce           # if vector count == 0, skip

.L_loop_vec:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_loop_vec

.L_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # scalar sum in low lane of xmm0

    cmpq    %rdi, %rcx
    jae     .L_done               # i >= n, all done

.L_loop_scalar:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .L_loop_scalar

.L_done:
    vzeroupper
    ret
