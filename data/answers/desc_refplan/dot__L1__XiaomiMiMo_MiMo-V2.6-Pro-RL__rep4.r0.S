        .text
        .globl  dot
        .type   dot, @function
dot:
        /* rdi = n, rsi = x, rdx = y, result in xmm0 */
        xorl    %ecx, %ecx              /* i = 0 */
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 (last full vector end) */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator = 0.0,0.0,0.0,0.0 */

        /* ---- vector part: 4 doubles at a time ---- */
        testq   %rax, %rax
        jz      .Lreduce
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm1            /* ymm1 = x[i .. i+3] */
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1     /* ymm1 *= y[i .. i+3] */
        vaddpd  %ymm1, %ymm0, %ymm0             /* acc += ymm1 */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jl      .Lvec

        /* ---- horizontal reduction of ymm0 into xmm0 ---- */
.Lreduce:
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = upper 128 bits of acc */
        vaddpd  %xmm1, %xmm0, %xmm0     /* fold upper half into lower */
        vpermilpd $0x1, %xmm0, %xmm1    /* swap the two lanes */
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0[0] = full 4-lane sum */

        /* ---- scalar part: the remaining n % 4 elements ---- */
.Lscalar:
        cmpq    %rdi, %rcx
        jge     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper                      /* does not modify xmm0 */
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
