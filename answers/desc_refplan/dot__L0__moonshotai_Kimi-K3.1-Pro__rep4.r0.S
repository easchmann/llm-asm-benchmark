    .text
    .globl dot
    .type dot, @function
dot:
    # ymm0 holds four partial sums.
    vxorpd      %ymm0, %ymm0, %ymm0

    # rax = n rounded down to a multiple of four; rcx = i.
    movq        %rdi, %rax
    andq        $-4, %rax
    xorl        %ecx, %ecx

.Lvector_loop:
    cmpq        %rax, %rcx
    jge         .Lreduce

    vmovupd     (%rsi,%rcx,8), %ymm1
    vmovupd     (%rdx,%rcx,8), %ymm2
    vmulpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm1, %ymm0, %ymm0

    addq        $4, %rcx
    jmp         .Lvector_loop

.Lreduce:
    # Add the upper two lanes to the lower two, then sum those lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vhaddpd     %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    cmpq        %rdi, %rcx
    jge         .Ldone

    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    incq        %rcx
    jmp         .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
