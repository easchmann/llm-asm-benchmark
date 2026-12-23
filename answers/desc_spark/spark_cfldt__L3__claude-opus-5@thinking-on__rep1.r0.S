/* spark_cfldt: largest stable timestep from primitive state array
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl)
 *     rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 *   q layout: 7 doubles per cell:
 *     [0]=density [1]=vx [2]=vy [3]=vz [4]=pressure [5]=gamma [6]=eint
 *
 *   m    = max_i ( |vx_i| + sqrt(gamma_i*p_i/rho_i) )
 *   rate = m * (1/dx)
 *   ret  = (rate == 0) ? DBL_MAX : cfl/rate
 */

        .section .rodata
        .align 32
.Lidx:                                  /* qword gather indices: 7*i, scale 8 -> 56*i bytes */
        .quad   0, 7, 14, 21
        .align 8
.Lone:
        .quad   0x3FF0000000000000       /* 1.0 */
.LDBLMAX:
        .quad   0x7FEFFFFFFFFFFFFF       /* DBL_MAX */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        vxorpd          %xmm2, %xmm2, %xmm2     /* running max (all rates are >= 0) */
        vpcmpeqd        %ymm5, %ymm5, %ymm5
        vpsrlq          $1, %ymm5, %ymm5        /* 0x7FFFFFFFFFFFFFFF x4 : abs mask */

        movq            %rdi, %rax              /* remaining cell count */
        cmpq            $4, %rax
        jl              .Ltail

        vmovdqa         .Lidx(%rip), %ymm4

        .align 16
.Lloop4:
        /* gather the four needed fields for 4 consecutive cells */
        vpcmpeqd        %ymm7, %ymm7, %ymm7
        vgatherqpd      %ymm7, (%rsi,%ymm4,8), %ymm3      /* rho   */
        vpcmpeqd        %ymm7, %ymm7, %ymm7
        vgatherqpd      %ymm7, 8(%rsi,%ymm4,8), %ymm8     /* vx    */
        vpcmpeqd        %ymm7, %ymm7, %ymm7
        vgatherqpd      %ymm7, 32(%rsi,%ymm4,8), %ymm9    /* p     */
        vpcmpeqd        %ymm7, %ymm7, %ymm7
        vgatherqpd      %ymm7, 40(%rsi,%ymm4,8), %ymm10   /* gamma */

        vmulpd          %ymm9, %ymm10, %ymm9    /* gamma*p        */
        vdivpd          %ymm3, %ymm9, %ymm9     /* gamma*p/rho    */
        vsqrtpd         %ymm9, %ymm9            /* sound speed    */
        vandpd          %ymm5, %ymm8, %ymm8     /* |vx|           */
        vaddpd          %ymm9, %ymm8, %ymm8     /* |vx| + cs      */
        vmaxpd          %ymm8, %ymm2, %ymm2

        addq            $224, %rsi              /* 4 cells * 56 bytes */
        subq            $4, %rax
        cmpq            $4, %rax
        jge             .Lloop4

        /* horizontal max of ymm2 -> xmm2 (scalar) */
        vextractf128    $1, %ymm2, %xmm3
        vmaxpd          %xmm3, %xmm2, %xmm2
        vunpckhpd       %xmm2, %xmm2, %xmm3
        vmaxsd          %xmm3, %xmm2, %xmm2

.Ltail:
        testq           %rax, %rax
        jle             .Ldone

        .align 16
.Ltloop:
        vmovsd          32(%rsi), %xmm3         /* p             */
        vmulsd          40(%rsi), %xmm3, %xmm3  /* * gamma       */
        vdivsd          (%rsi), %xmm3, %xmm3    /* / rho         */
        vsqrtsd         %xmm3, %xmm3, %xmm3     /* sound speed   */
        vmovsd          8(%rsi), %xmm8          /* vx            */
        vandpd          %xmm5, %xmm8, %xmm8     /* |vx|          */
        vaddsd          %xmm3, %xmm8, %xmm8
        vmaxsd          %xmm8, %xmm2, %xmm2
        addq            $56, %rsi
        decq            %rax
        jnz             .Ltloop

.Ldone:
        /* rate = m * (1/dx) */
        vmovsd          .Lone(%rip), %xmm3
        vdivsd          %xmm0, %xmm3, %xmm3     /* 1/dx */
        vmulsd          %xmm3, %xmm2, %xmm2     /* rate */

        vxorpd          %xmm4, %xmm4, %xmm4
        vucomisd        %xmm4, %xmm2
        je              .Lzerorate

        vdivsd          %xmm2, %xmm1, %xmm0     /* cfl / rate */
        vzeroupper
        ret

.Lzerorate:
        vmovsd          .LDBLMAX(%rip), %xmm0
        vzeroupper
        ret

        .size   spark_cfldt, .-spark_cfldt
        .section        .note.GNU-stack,"",@progbits
