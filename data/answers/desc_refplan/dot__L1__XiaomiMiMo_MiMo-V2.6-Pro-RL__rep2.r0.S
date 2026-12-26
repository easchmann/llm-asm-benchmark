        .text
        .globl  dot
        .type   dot, @function
dot:
        vpxor   %ymm0, %ymm0, %ymm0          # vector accumulator = 0

        movq    %rdi, %rax
        andq    $-4, %rax                    # rax = n & ~3  (vectorized length)
        xorl    %ecx, %ecx                   # i = 0 (zeroes rcx as well)

        .p2align 4
.Lvec:
        cmpq    %rax, %rcx
        jae     .Lreduce
        vmovupd 8(%rsi,%rcx,8), %ymm1, %ymm1 # x[i..i+3]
        vmulpd  8(%rdx,%rcx,8), %ymm1, %ymm1 # * y[i..i+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rcx
        jmp     .Lvec

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1        # upper 128 bits
        vaddpd  %xmm1, %xmm0, %xmm0          # now two partial sums in xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1        # xmm1 = xmm0[1]
        vaddsd  %xmm1, %xmm0, %xmm0          # single sum in the low lane

.Lsca:
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmovsd  8(%rsi,%rcx,8), %xmm1, %xmm1
        vmulsd  8(%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        jmp     .Lsca

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
