    .text
    .globl dot
    .type dot, @function
dot:
    # n = rdi, x = rsi, y = rdx
    vxorpd  %ymm0, %ymm0, %ymm0       # Four partial sums, initially zero

    movq    %rdi, %rax
    andq    $-4, %rax                 # Number of elements in the vector part
    xorl    %ecx, %ecx                # i = 0

.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lreduce

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lreduce:
    # Add the high two lanes to the low two lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining two lanes; the result is in xmm0[63:0].
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
