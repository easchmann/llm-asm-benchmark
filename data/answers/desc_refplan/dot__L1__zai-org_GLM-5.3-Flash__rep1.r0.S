/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
 * AVX (256-bit), no AVX-512, no calls.
 */
        .text
        .globl  dot
        .p2align 4
dot:
        /* rax = n & -4 : number of elements handled by the vector loop */
        mov     rax, rdi
        and     rax, -4

        /* clear the 4-lane accumulator */
        vxorpd  ymm0, ymm0, ymm0

        xor     ecx, ecx                /* i = 0 */
        test    rax, rax
        je      .Lreduce

.Lvec_loop:
        vmovupd ymm1, [rsi + rcx*8]     /* x[i..i+3]            */
        vmulpd  ymm1, ymm1, [rdx + rcx*8] /* x[i..i+3] * y[i..i+3] */
        vaddpd  ymm0, ymm0, ymm1        /* accumulate (4 lanes)  */
        add     rcx, 4
        cmp     rcx, rax
        jb      .Lvec_loop

.Lreduce:
        /* fold upper 128 bits into lower 128 bits */
        vextractf128 xmm1, ymm0, $1
        vaddpd  xmm0, xmm0, xmm1
        /* fold the two remaining lanes */
        vpermilpd xmm1, xmm0, $1
        vaddsd  xmm0, xmm0, xmm1

        /* scalar tail: i = n & -4 ... n-1 ; skipped entirely when rax >= n */
.Ltail_loop:
        cmp     rcx, rdi
        jae     .Ldone
        vmovsd  xmm1, [rsi + rcx*8]
        vmulsd  xmm1, xmm1, [rdx + rcx*8]
        vaddsd  xmm0, xmm0, xmm1
        inc     rcx
        jmp     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .type   dot, @function
        .size   dot, .-dot
