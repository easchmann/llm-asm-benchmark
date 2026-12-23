/* ni_flattening: flattening coefficient for a 7-variable primitive state array */
/* call-id: 021885 */

        .section .rodata
        .align 32
.LCone:  .quad 0x3ff0000000000000, 0x3ff0000000000000
         .quad 0x3ff0000000000000, 0x3ff0000000000000   /* 1.0   */
        .align 32
.LCzero: .quad 0, 0, 0, 0                               /* 0.0   */
        .align 32
.LC085:  .quad 0x3feb333333333333, 0x3feb333333333333
         .quad 0x3feb333333333333, 0x3feb333333333333   /* 0.85  */
        .align 32
.LC075:  .quad 0x3fe8000000000000, 0x3fe8000000000000
         .quad 0x3fe8000000000000, 0x3fe8000000000000   /* 0.75  */
        .align 32
.LC010:  .quad 0x3fb999999999999a, 0x3fb999999999999a
         .quad 0x3fb999999999999a, 0x3fb999999999999a   /* 0.10  */
        .align 32
.LC050:  .quad 0x3fe0000000000000, 0x3fe0000000000000
         .quad 0x3fe0000000000000, 0x3fe0000000000000   /* 0.50  */
        .align 32
.LCtiny: .quad 0x2b2bff2ee48e0530, 0x2b2bff2ee48e0530
         .quad 0x2b2bff2ee48e0530, 0x2b2bff2ee48e0530   /* 1e-99 */
        .align 32
.LCabs:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
         .quad 0x7fffffffffffffff, 0x7fffffffffffffff   /* |x| mask */
        .align 32
.LCidx:  .quad 0, 56, 112, 168                          /* cell stride indices */

        .text
        .globl ni_flattening
        .type  ni_flattening, @function

/* rdi = n, rsi = q, rdx = flat */
ni_flattening:
        testq   %rdi, %rdi
        jle     .Lret                   /* nothing to do */

        /* persistent constants */
        vmovapd .LCabs(%rip),  %ymm15   /* abs mask      */
        vmovdqa .LCidx(%rip),  %ymm14   /* gather index  */
        vmovapd .LCone(%rip),  %ymm13   /* 1.0           */
        vmovapd .LC085(%rip),  %ymm12   /* 0.85          */
        vmovapd .LC075(%rip),  %ymm11   /* 0.75          */

        cmpq    $4, %rdi
        jb      .Ltail

/* ---------------- 4 cells per iteration (AVX2 gather) ---------------- */
        .align 16
.Lmain:
        /* d1 = |p[i+1] - p[i-1]| */
        vpcmpeqd %ymm0, %ymm0, %ymm0
        vgatherqpd %ymm0, 200(%rsi,%ymm14,1), %ymm1     /* p[i+1]  */
        vpcmpeqd %ymm0, %ymm0, %ymm0
        vgatherqpd %ymm0, 88(%rsi,%ymm14,1),  %ymm2     /* p[i-1]  */
        vsubpd  %ymm2, %ymm1, %ymm1
        vandpd  %ymm15, %ymm1, %ymm1                    /* d1      */

        /* d2 = |p[i+2] - p[i-2]|, b = d1 / max(d2,1e-99) */
        vpcmpeqd %ymm0, %ymm0, %ymm0
        vgatherqpd %ymm0, 256(%rsi,%ymm14,1), %ymm2     /* p[i+2]  */
        vpcmpeqd %ymm0, %ymm0, %ymm0
        vgatherqpd %ymm0, 32(%rsi,%ymm14,1),  %ymm3     /* p[i-2]  */
        vsubpd  %ymm3, %ymm2, %ymm2
        vandpd  %ymm15, %ymm2, %ymm2                    /* d2      */
        vmaxpd  .LCtiny(%rip), %ymm2, %ymm2
        vdivpd  %ymm2, %ymm1, %ymm4                     /* b       */

        /* z = d1 / (gamma[i]*p[i]) */
        vpcmpeqd %ymm0, %ymm0, %ymm0
        vgatherqpd %ymm0, 144(%rsi,%ymm14,1), %ymm5     /* p[i]    */
        vpcmpeqd %ymm0, %ymm0, %ymm0
        vgatherqpd %ymm0, 152(%rsi,%ymm14,1), %ymm6     /* gamma[i]*/
        vmulpd  %ymm6, %ymm5, %ymm5
        vdivpd  %ymm5, %ymm1, %ymm7                     /* z       */

        /* a = max(0, min(1, (0.85-b)/0.10)) */
        vsubpd  %ymm4, %ymm12, %ymm4
        vdivpd  .LC010(%rip), %ymm4, %ymm4
        vminpd  %ymm13, %ymm4, %ymm4
        vmaxpd  .LCzero(%rip), %ymm4, %ymm4             /* a       */

        /* g = max(a, min(1, (0.75-z)/0.50)) */
        vsubpd  %ymm7, %ymm11, %ymm7
        vdivpd  .LC050(%rip), %ymm7, %ymm7
        vminpd  %ymm13, %ymm7, %ymm7
        vmaxpd  %ymm4, %ymm7, %ymm7
        vminpd  %ymm13, %ymm7, %ymm7                    /* min(1,g)*/

        /* select g where u[i+1] < u[i], else 1.0 */
        vpcmpeqd %ymm0, %ymm0, %ymm0
        vgatherqpd %ymm0, 176(%rsi,%ymm14,1), %ymm8     /* u[i+1]  */
        vpcmpeqd %ymm0, %ymm0, %ymm0
        vgatherqpd %ymm0, 120(%rsi,%ymm14,1), %ymm9     /* u[i]    */
        vcmpltpd %ymm9, %ymm8, %ymm8
        vblendvpd %ymm8, %ymm7, %ymm13, %ymm7

        vmovupd %ymm7, (%rdx)

        addq    $224, %rsi              /* 4 cells * 56 bytes */
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lmain

        testq   %rdi, %rdi
        jz      .Ldone

/* ---------------------------- scalar tail ---------------------------- */
        .align 16
.Ltail:
        vmovsd  200(%rsi), %xmm1                        /* p[i+1]  */
        vsubsd  88(%rsi), %xmm1, %xmm1
        vandpd  %xmm15, %xmm1, %xmm1                    /* d1      */

        vmovsd  256(%rsi), %xmm2                        /* p[i+2]  */
        vsubsd  32(%rsi), %xmm2, %xmm2
        vandpd  %xmm15, %xmm2, %xmm2                    /* d2      */
        vmaxsd  .LCtiny(%rip), %xmm2, %xmm2
        vdivsd  %xmm2, %xmm1, %xmm4                     /* b       */

        vmovsd  152(%rsi), %xmm5                        /* gamma[i]*/
        vmulsd  144(%rsi), %xmm5, %xmm5                 /* *p[i]   */
        vdivsd  %xmm5, %xmm1, %xmm7                     /* z       */

        vsubsd  %xmm4, %xmm12, %xmm4                    /* 0.85-b  */
        vdivsd  .LC010(%rip), %xmm4, %xmm4
        vminsd  %xmm13, %xmm4, %xmm4
        vmaxsd  .LCzero(%rip), %xmm4, %xmm4             /* a       */

        vsubsd  %xmm7, %xmm11, %xmm7                    /* 0.75-z  */
        vdivsd  .LC050(%rip), %xmm7, %xmm7
        vminsd  %xmm13, %xmm7, %xmm7
        vmaxsd  %xmm4, %xmm7, %xmm7
        vminsd  %xmm13, %xmm7, %xmm7

        vmovsd  176(%rsi), %xmm8                        /* u[i+1]  */
        vmovsd  120(%rsi), %xmm9                        /* u[i]    */
        vcmpltsd %xmm9, %xmm8, %xmm8
        vblendvpd %xmm8, %xmm7, %xmm13, %xmm7

        vmovsd  %xmm7, (%rdx)

        addq    $56, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltail

.Ldone:
        vzeroupper
.Lret:
        ret

        .size ni_flattening, .-ni_flattening
        .section .note.GNU-stack,"",@progbits
