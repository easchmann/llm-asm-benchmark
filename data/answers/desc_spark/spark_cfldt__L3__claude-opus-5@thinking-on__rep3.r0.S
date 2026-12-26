/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * SysV AMD64:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * Layout: 7 doubles per cell: [0]=rho [1]=vx [2]=vy [3]=vz [4]=p [5]=gamma [6]=eint
 *
 * rate_i = (|vx_i| + sqrt(gamma_i*p_i/rho_i)) * (1/dx)
 * return cfl / max(rate_i)   (DBL_MAX if max == 0)
 *
 * call-id: 709361
 */

        .section .rodata
        .align 32
.Lidx_rho:
        .quad 0, 7, 14, 21
        .align 32
.Lidx_vx:
        .quad 1, 8, 15, 22
        .align 32
.Lidx_p:
        .quad 4, 11, 18, 25
        .align 32
.Lidx_g:
        .quad 5, 12, 19, 26
        .align 32
.Linc:
        .quad 28, 28, 28, 28
        .align 8
.Lone:
        .quad 0x3ff0000000000000          /* 1.0 */
.Labs:
        .quad 0x7fffffffffffffff          /* fabs mask */
.Ldblmax:
        .quad 0x7fefffffffffffff          /* DBL_MAX */

        .text
        .globl spark_cfldt
        .type  spark_cfldt,@function
spark_cfldt:
        /* cfl -> xmm14 */
        vmovapd         %xmm1, %xmm14

        /* inv = 1.0 / dx, broadcast to ymm1 */
        vmovsd          .Lone(%rip), %xmm2
        vdivsd          %xmm0, %xmm2, %xmm2
        vbroadcastsd    %xmm2, %ymm1

        /* abs mask */
        vbroadcastsd    .Labs(%rip), %ymm2

        /* accumulator = 0.0 */
        vxorpd          %ymm0, %ymm0, %ymm0

        /* number of full 4-cell blocks */
        movq            %rdi, %rcx
        shrq            $2, %rcx
        jz              .Lreduce

        vmovdqa         .Lidx_rho(%rip), %ymm3
        vmovdqa         .Lidx_vx(%rip),  %ymm4
        vmovdqa         .Lidx_p(%rip),   %ymm5
        vmovdqa         .Lidx_g(%rip),   %ymm6
        vmovdqa         .Linc(%rip),     %ymm12

        .align 16
.Lloop4:
        vpcmpeqd        %ymm11, %ymm11, %ymm11
        vgatherqpd      %ymm11, (%rsi,%ymm3,8), %ymm7    /* rho   */
        vpcmpeqd        %ymm11, %ymm11, %ymm11
        vgatherqpd      %ymm11, (%rsi,%ymm4,8), %ymm8    /* vx    */
        vpcmpeqd        %ymm11, %ymm11, %ymm11
        vgatherqpd      %ymm11, (%rsi,%ymm5,8), %ymm9    /* p     */
        vpcmpeqd        %ymm11, %ymm11, %ymm11
        vgatherqpd      %ymm11, (%rsi,%ymm6,8), %ymm10   /* gamma */

        vmulpd          %ymm9,  %ymm10, %ymm10           /* g*p          */
        vdivpd          %ymm7,  %ymm10, %ymm10           /* g*p/rho      */
        vsqrtpd         %ymm10, %ymm10                   /* cs           */
        vandpd          %ymm2,  %ymm8,  %ymm8            /* |vx|         */
        vaddpd          %ymm10, %ymm8,  %ymm8            /* |vx| + cs    */
        vmulpd          %ymm1,  %ymm8,  %ymm8            /* * (1/dx)     */
        vmaxpd          %ymm8,  %ymm0,  %ymm0

        vpaddq          %ymm12, %ymm3, %ymm3
        vpaddq          %ymm12, %ymm4, %ymm4
        vpaddq          %ymm12, %ymm5, %ymm5
        vpaddq          %ymm12, %ymm6, %ymm6

        decq            %rcx
        jnz             .Lloop4

.Lreduce:
        /* horizontal max of ymm0 -> xmm0 */
        vextractf128    $1, %ymm0, %xmm3
        vmaxpd          %xmm3, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm3
        vmaxsd          %xmm3, %xmm0, %xmm0

        /* scalar tail: cells [n & ~3, n) */
        movq            %rdi, %rax
        andq            $-4, %rax
        imulq           $56, %rax, %r8
        addq            %rsi, %r8
        cmpq            %rdi, %rax
        jge             .Lfinish

        .align 16
.Ltail:
        vmovsd          0(%r8),  %xmm7                   /* rho   */
        vmovsd          8(%r8),  %xmm8                   /* vx    */
        vmovsd          32(%r8), %xmm9                   /* p     */
        vmovsd          40(%r8), %xmm10                  /* gamma */
        vmulsd          %xmm9,  %xmm10, %xmm10
        vdivsd          %xmm7,  %xmm10, %xmm10
        vsqrtsd         %xmm10, %xmm10, %xmm10
        vandpd          %xmm2,  %xmm8,  %xmm8
        vaddsd          %xmm10, %xmm8,  %xmm8
        vmulsd          %xmm1,  %xmm8,  %xmm8
        vmaxsd          %xmm8,  %xmm0,  %xmm0

        addq            $56, %r8
        incq            %rax
        cmpq            %rdi, %rax
        jl              .Ltail

.Lfinish:
        vzeroupper
        vxorpd          %xmm3, %xmm3, %xmm3
        vucomisd        %xmm3, %xmm0
        je              .Lzero
        vdivsd          %xmm0, %xmm14, %xmm0
        ret

.Lzero:
        vmovsd          .Ldblmax(%rip), %xmm0
        ret

        .size spark_cfldt, .-spark_cfldt
        .section .note.GNU-stack,"",@progbits
