        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
        .p2align 4
spark_shockdetect:
        /*
         * rdi = n, rsi = q, xmm0 = tiny, rdx = shock
         * cell j starts at q + 56*(j+1) bytes
         *   rho  = +0, u = +8, p = +32, gamma = +40
         */

        vmovdqa         L_idx(%rip), %ymm10             /* [0,56,112,168] */
        vpcmpeqq        %ymm11, %ymm11, %ymm11          /* gather mask: all ones */
        vmovdqa         L_half(%rip), %ymm13            /* 0.5 */
        vmovdqa         L_tenth(%rip), %ymm14           /* 0.1  (same double as C 0.1) */
        vmovdqa         L_abs(%rip), %ymm15             /* sign-bit clear mask */
        vxorpd          %ymm9, %ymm9, %ymm9             /* 0.0 */
        vbroadcastsd    %xmm0, %ymm12                   /* tiny */

        mov             %rdi, %r8
        and             $3, %r8                         /* scalar tail count */
        shr             $2, %rdi                        /* number of 4-cell blocks */
        test            %rdi, %rdi
        jz              L_tail

        /* %rsi = q + 56*k, %rdx = &shock[k], k = 0,4,8,... */
L_block:
        /* ymm2 = u[i-1..i+2], ymm0 = p[i-1..i+2], ymm4 = gamma[i-1..i+2], ymm6 = rho[i-1..i+2] */
        vgatherqpd      %ymm11, 8(%rsi,%ymm10,1), %ymm2
        vgatherqpd      %ymm11, 32(%rsi,%ymm10,1), %ymm0
        vgatherqpd      %ymm11, 40(%rsi,%ymm10,1), %ymm4
        vgatherqpd      %ymm11, 0(%rsi,%ymm10,1), %ymm6
        /* ymm3 = u[i+1..i+4], ymm1 = p[i+1..i+4], ymm5 = gamma[i+1..i+4], ymm7 = rho[i+1..i+4] */
        vgatherqpd      %ymm11, 120(%rsi,%ymm10,1), %ymm3
        vgatherqpd      %ymm11, 144(%rsi,%ymm10,1), %ymm1
        vgatherqpd      %ymm11, 152(%rsi,%ymm10,1), %ymm5
        vgatherqpd      %ymm11, 112(%rsi,%ymm10,1), %ymm7

        /* c[i-1..i+2]  -> ymm4 */
        vmulpd          %ymm0, %ymm4, %ymm4             /* gamma*p */
        vmaxpd          %ymm12, %ymm6, %ymm6            /* max(rho, tiny) */
        vdivpd          %ymm6, %ymm4, %ymm4
        vsqrtpd         %ymm4, %ymm4

        /* c[i+1..i+4]  -> ymm5 */
        vmulpd          %ymm1, %ymm5, %ymm5
        vmaxpd          %ymm12, %ymm7, %ymm7
        vdivpd          %ymm7, %ymm5, %ymm5
        vsqrtpd         %ymm5, %ymm5

        /* grad = |0.5*(p[i+1] - p[i-1])|  -> ymm6 */
        vsubpd          %ymm0, %ymm1, %ymm6
        vmulpd          %ymm13, %ymm6, %ymm6
        vandpd          %ymm15, %ymm6, %ymm6

        /* div = 0.5*(u[i+1] - u[i-1])  -> ymm2 */
        vsubpd          %ymm2, %ymm3, %ymm2
        vmulpd          %ymm13, %ymm2, %ymm2

        /* p[i] = [p(i),p(i+1),p(i+2),p(i+3)] -> ymm3 */
        vpermpd         $57, %ymm0, %ymm3               /* [p(i),p(i+1),p(i+2),-] */
        vpermpd         $164, %ymm1, %ymm7              /* [-,-,-,p(i+3)] */
        vblendpd        $8, %ymm7, %ymm3, %ymm3

        /* pmin -> ymm0 */
        vminpd          %ymm3, %ymm0, %ymm0
        vminpd          %ymm1, %ymm0, %ymm0
        vmulpd          %ymm13, %ymm0, %ymm0            /* 0.5*pmin */

        /* c[i] = [c(i),c(i+1),c(i+2),c(i+3)] -> ymm7 */
        vpermpd         $57, %ymm4, %ymm7
        vpermpd         $164, %ymm5, %ymm1
        vblendpd        $8, %ymm1, %ymm7, %ymm7

        /* cmin -> ymm4 */
        vminpd          %ymm7, %ymm4, %ymm4
        vminpd          %ymm5, %ymm4, %ymm4
        vmulpd          %ymm14, %ymm4, %ymm4            /* 0.1*cmin */
        vsubpd          %ymm4, %ymm9, %ymm4             /* -(0.1*cmin) */

        vcmppd          $13, %ymm2, %ymm4, %ymm4        /* -(0.1*cmin) >= div */
        vcmppd          $13, %ymm0, %ymm6, %ymm6        /* grad >= 0.5*pmin */
        vandpd          %ymm4, %ymm6, %ymm6
        vpsrlq          $63, %ymm6, %ymm6               /* 1 or 0 per lane */
        vmovdqu         %ymm6, (%rdx)                   /* shock[i..i+3] */

        add             $224, %rsi                      /* 4 cells * 56 bytes */
        add             $32, %rdx                       /* 4 longs */
        dec             %rdi
        jnz             L_block

L_tail:
        test            %r8, %r8
        jz              L_done

        /* %rsi = q + 56*i, %rdx = &shock[i] */
L_tail_loop:
        vmovsd          32(%rsi), %xmm0                 /* p[i-1] */
        vmovsd          88(%rsi), %xmm1                 /* p[i] */
        vmovsd          144(%rsi), %xmm2                /* p[i+1] */
        vmovsd          8(%rsi), %xmm3                  /* u[i-1] */
        vmovsd          120(%rsi), %xmm4                /* u[i+1] */

        /* c[i-1] */
        vmovsd          40(%rsi), %xmm5                 /* gamma[i-1] */
        vmulsd          %xmm0, %xmm5, %xmm5
        vmovsd          0(%rsi), %xmm8                  /* rho[i-1] */
        vmaxsd          %xmm12, %xmm8, %xmm8
        vdivsd          %xmm8, %xmm5, %xmm5
        vsqrtsd         %xmm5, %xmm5, %xmm5

        /* c[i] */
        vmovsd          96(%rsi), %xmm6                 /* gamma[i] */
        vmulsd          %xmm1, %xmm6, %xmm6
        vmovsd          56(%rsi), %xmm8                 /* rho[i] */
        vmaxsd          %xmm12, %xmm8, %xmm8
        vdivsd          %xmm8, %xmm6, %xmm6
        vsqrtsd         %xmm6, %xmm6, %xmm6

        /* c[i+1] */
        vmovsd          152(%rsi), %xmm7                /* gamma[i+1] */
        vmulsd          %xmm2, %xmm7, %xmm7
        vmovsd          112(%rsi), %xmm8                /* rho[i+1] */
        vmaxsd          %xmm12, %xmm8, %xmm8
        vdivsd          %xmm8, %xmm7, %xmm7
        vsqrtsd         %xmm7, %xmm7, %xmm7

        /* div = 0.5*(u[i+1] - u[i-1]) */
        vsubsd          %xmm3, %xmm4, %xmm4
        vmulsd          %xmm13, %xmm4, %xmm4

        /* grad = |0.5*(p[i+1] - p[i-1])| */
        vsubsd          %xmm0, %xmm2, %xmm3
        vmulsd          %xmm13, %xmm3, %xmm3
        vandpd          %xmm15, %xmm3, %xmm3

        /* pmin */
        vminsd          %xmm1, %xmm0, %xmm0
        vminsd          %xmm2, %xmm0, %xmm2
        vmulsd          %xmm13, %xmm2, %xmm2            /* 0.5*pmin */

        /* condition 1: grad >= 0.5*pmin */
        vcomisd         %xmm2, %xmm3
        setae           %al

        /* cmin */
        vminsd          %xmm6, %xmm5, %xmm5
        vminsd          %xmm7, %xmm5, %xmm5
        vmulsd          %xmm14, %xmm5, %xmm5            /* 0.1*cmin */
        vsubsd          %xmm5, %xmm9, %xmm5             /* -(0.1*cmin) */

        /* condition 2: -(0.1*cmin) >= div */
        vcomisd         %xmm4, %xmm5
        setae           %cl

        and             %cl, %al
        movzbl          %al, %eax
        movq            %rax, (%rdx)

        add             $56, %rsi
        add             $8, %rdx
        dec             %r8
        jnz             L_tail_loop

L_done:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .balign 32
L_idx:
        .quad   0, 56, 112, 168
        .balign 32
L_half:
        .double 0.5, 0.5, 0.5, 0.5
        .balign 32
L_tenth:
        .double 0.1, 0.1, 0.1, 0.1
        .balign 32
L_abs:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
