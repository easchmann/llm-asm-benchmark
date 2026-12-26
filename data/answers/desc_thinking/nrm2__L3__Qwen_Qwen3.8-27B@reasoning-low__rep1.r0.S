    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    movq    %rdi, %rax              # rax = n
    vpxor   %ymm0, %ymm0, %ymm0    # ymm0 = {0,0,0,0} accumulator

    # Compute 32-byte aligned pointer ahead of rsi
    movq    %rsi, %r10
    orq     $31, %r10
    andq    $-32, %r10

    # Head: process scalar elements until rsi is 32-byte aligned
.Lhead:
    cmpq    %r10, %rsi
    jge     .Lhead_end
    vmovsd  (%rsi), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %ymm0, %ymm0
    addq    $8, %rsi
    decq    %rax
    jmp     .Lhead
.Lhead_end:

    # Main loop: process 4 doubles per iteration (aligned)
.Lmain:
    cmpq    $4, %rax
    jl      .Lmain_end
    vmovapd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rax
    jmp     .Lmain
.Lmain_end:

    # Tail: process remaining 0-3 elements
.Ltail:
    testq   %rax, %rax
    jz      .Lfinish
    vmovsd  (%rsi), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %ymm0, %ymm0
    addq    $8, %rsi
    decq    %rax
    jmp     .Ltail
.Lfinish:

    # Horizontal sum of ymm0 = {s0, s1, s2, s3}
    vmovupd     %ymm0, %xmm1            # xmm1 = {s0, s1}
    vextractf128 $1, %ymm0, %xmm2      # xmm2 = {s2, s3}
    vaddpd      %xmm2, %xmm1, %xmm1    # xmm1 = {s0+s2, s1+s3}
    vshufpd     $1, %xmm1, %xmm1, %xmm2 # xmm2 = {s1+s3, s0+s2}
    vaddpd      %xmm2, %xmm1, %xmm1    # xmm1 = {total, total}
    vsqrtsd     %xmm1, %xmm1, %xmm0    # xmm0 = sqrt(total)
    ret

    .size nrm2, .-nrm2
