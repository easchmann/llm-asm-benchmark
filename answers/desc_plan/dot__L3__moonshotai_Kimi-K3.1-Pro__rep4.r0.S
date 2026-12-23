        .text
        .globl  dot
        .type   dot, @function
dot:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorl    %eax, %eax
        movq    %rdi, %rcx
        andq    $-16, %rcx              /* n rounded down to a multiple of 16 */
        movq    %rdi, %r8
        andq    $-4, %r8                /* n rounded down to a multiple of 4 */

.Lloop16:
        cmpq    %rcx, %rax
        jae     .Lloop4

        vmovupd (%rsi,%rax,8), %ymm4
        vmovupd (%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi,%rax,8), %ymm4
        vmovupd 32(%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi,%rax,8), %ymm4
        vmovupd 64(%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi,%rax,8), %ymm4
        vmovupd 96(%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $16, %rax
        jmp     .Lloop16

.Lloop4:
        cmpq    %r8, %rax
        jae     .Lreduce

        vmovupd (%rsi,%rax,8), %ymm4
        vmovupd (%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $4, %rax
        jmp     .Lloop4

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar:
        cmpq    %rdi, %rax
        jae     .Ldone

        vmovsd  (%rsi,%rax,8), %xmm4
        vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        addq    $1, %rax
        jmp     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
