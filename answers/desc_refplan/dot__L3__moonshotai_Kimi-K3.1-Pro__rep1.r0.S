.text
.globl dot
.type dot, @function
dot:
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4
    vxorpd  %ymm0, %ymm0, %ymm0     # four partial sums

    cmpq    %rax, %rcx
    jge     .Lreduce

.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  (%rdx, %rcx, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # combine 256-bit accumulator into 128 bits
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # sum the remaining two doubles

    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  (%rdx, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size dot, .-dot

.section .note.GNU-stack,"",@progbits
