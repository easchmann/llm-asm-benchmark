    .text
    .globl dot
    .type dot, @function
dot:
    # rax = n rounded down to a multiple of four
    movq    %rdi, %rax
    andq    $-4, %rax

    # rcx = element index; ymm0 = four-lane accumulator
    xorl    %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0

    cmpq    %rax, %rcx
    jae     .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector_loop

.Lreduce:
    # Add the upper two lanes to the lower two lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining two doubles.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the zero to three remaining elements.
    .p2align 4
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmovsd  (%rdx, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
