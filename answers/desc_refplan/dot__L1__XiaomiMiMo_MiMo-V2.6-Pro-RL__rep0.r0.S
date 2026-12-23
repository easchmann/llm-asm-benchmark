        .text
        .globl  dot
        .type   dot, @function
dot:
        // System V ABI: n in %rdi, x in %rsi, y in %rdx, result in %xmm0
        // All registers used here are caller-saved; nothing needs saving.

        vzeroupper                      // leave upper halves of ymm clean
        vxorpd  %ymm0, %ymm0, %ymm0     // ymm0 = four partial sums, all 0.0

        movq    %rdi, %rax              // rax = n & -4 (largest multiple of 4 <= n)
        andq    $-4, %rax
        xorl    %ecx, %ecx              // i = 0
        testq   %rax, %rax
        jz      .Lreduce

.Lvector:
        vmovupd (%rsi,%rcx,8), %ymm1    // x[i..i+3]
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1   // * y[i..i+3]
        vaddpd  %ymm1, %ymm0, %ymm0     // accumulate
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvector

.Lreduce:
        // Horizontally reduce the four lanes of ymm0 into the low lane of xmm0.
        vextractf128 $1, %ymm0, %xmm1   // xmm1 = (a2, a3)
        vaddpd  %xmm1, %xmm0, %xmm0     // xmm0 = (a0+a2, a1+a3)
        vpermilpd $1, %xmm0, %xmm1      // xmm1 = (a1+a3, a0+a2)
        vaddsd  %xmm1, %xmm0, %xmm0     // low 64 bits = a0+a1+a2+a3

        cmpq    %rdi, %rcx
        jae     .Ldone

.Lscalar:                               // tail: i = n mod 4 remaining elements
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar

.Ldone:
        vzeroupper                      // zeros ymm upper halves, keeps xmm0
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
