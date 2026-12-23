        .text
        .globl  dot
        .type   dot, @function
dot:
        vpxor   %ymm0, %ymm0, %ymm0             # vector accumulator = 0

        movq    %rdi, %rax
        andq    $-4, %rax                       # rax = n & ~3 (vectorized length)
        xorl    %ecx, %ecx                      # i = 0

        .p2align 4
.Lvec:
        cmpq    %rax, %rcx
        jae     .Lreduce
        vmovupd (%rsi,%rcx,8), %ymm1             # x[i..i+3]
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1      # * y[i..i+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rcx
        jmp     .Lvec

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1            # upper 128 bits
        vaddpd  %xmm1, %xmm0, %xmm0              # two partials in xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1            # xmm1[0] = xmm0[1]
        vaddsd  %xmm1, %xmm0, %xmm0              # single sum in low lane

.Lsca:
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        jmp     .Lsca

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
