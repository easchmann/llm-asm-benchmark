/* dot: double dot(long n, const double *x, const double *y)   x86-64 SysV */
        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /*  rdi = n,  rsi = x,  rdx = y  */
        vxorpd  %ymm0, %ymm0, %ymm0      /* accA = 0 */
        vxorpd  %ymm1, %ymm1, %ymm1      /* accB = 0 */

        /* main loop: 8 doubles (2 x ymm) per iteration */
        mov     %rdi, %rcx
        shr     $3, %rcx
        je      .Lrest4
        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm2
        vmulpd  (%rdx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm3
        vmulpd  32(%rdx), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        add     $64, %rsi
        add     $64, %rdx
        dec     %rcx
        jne     .Lloop8

.Lrest4:
        /* one more ymm (4 doubles) if n & 4 */
        test    $4, %rdi
        jz      .Lreduce
        vmovupd (%rsi), %ymm2
        vmulpd  (%rdx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $32, %rsi
        add     $32, %rdx

.Lreduce:
        /* horizontal collapse of the vector accumulators into xmm0[63:0] */
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1        /* swap the two doubles */
        vaddsd  %xmm1, %xmm0, %xmm0       /* total in low 64 bits */

        /* scalar tail: n & 3 elements */
        mov     %rdi, %rcx
        and     $3, %rcx
        je      .Ldone
        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        add     $8, %rsi
        add     $8, %rdx
        dec     %rcx
        jne     .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
