    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    # Ensure no dirty upper YMM state is left behind for the caller.
    vzeroupper

    # rax = n & -4 : number of elements covered by the vector loop
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = 4-lane accumulator, rcx = i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx

    testq   %rax, %rax
    jz      .Lreduce

    .p2align 4
.Lvloop:
    vmovupd (%rsi,%rcx,8), %ymm1        # x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 # * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvloop

.Lreduce:
    # horizontal reduction of ymm0 -> sum in the low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1       # upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0         # [a0+a2, a1+a3, ...]
    vpermilpd $1, %xmm0, %xmm1          # xmm1[0] = xmm0[1]
    vaddsd  %xmm1, %xmm0, %xmm0         # scalar sum of all 4 lanes

    # scalar tail: i = (n & -4) .. n-1
    cmpq    %rdi, %rcx
    jae     .Ldone

    .p2align 4
.Lsloop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lsloop

.Ldone:
    # zeros the upper halves of all YMM registers, leaves xmm0[0] intact
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
