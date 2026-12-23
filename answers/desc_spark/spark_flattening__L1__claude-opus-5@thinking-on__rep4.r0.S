/* void spark_flattening(long n, const double *q, double *flat)
 * call-id: 403925
 * rdi = n, rsi = q, rdx = flat
 * cell stride = 7 doubles = 56 bytes; q points at cell -3
 */
        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/* ---- f(j) for cell pointer \r = q + 56*(j+3); result in %xmm0 ----
 * fixed registers:
 *   xmm8 = 0.85, xmm9 = 0.85-0.75, xmm10 = 0.75,
 *   xmm12 = 1.0, xmm13 = 1e-99, xmm14 = abs mask, xmm15 = 0.0
 * clobbers: xmm0, xmm1, xmm2
 */
        .macro  FCALC r
        vmovsd    88(\r), %xmm0            /* p[j+1]                      */
        vsubsd    -24(\r), %xmm0, %xmm0    /* p[j+1] - p[j-1]             */
        vandpd    %xmm14, %xmm0, %xmm0     /* d1                          */
        vmovsd    144(\r), %xmm1           /* p[j+2]                      */
        vsubsd    -80(\r), %xmm1, %xmm1    /* p[j+2] - p[j-2]             */
        vandpd    %xmm14, %xmm1, %xmm1     /* d2                          */
        vmaxsd    %xmm13, %xmm1, %xmm1     /* max(d2, 1e-99)              */
        vdivsd    %xmm1, %xmm0, %xmm1      /* beta = d1/max(d2,1e-99)     */
        vmovsd    40(\r), %xmm2            /* gamma[j]                    */
        vmulsd    32(\r), %xmm2, %xmm2     /* gamma[j]*p[j]               */
        vdivsd    %xmm2, %xmm0, %xmm2      /* z = d1/(gamma*p)            */
        vsubsd    %xmm1, %xmm8, %xmm0      /* 0.85 - beta                 */
        vdivsd    %xmm9, %xmm0, %xmm0      /* /(0.85-0.75)                */
        vminsd    %xmm12, %xmm0, %xmm0     /* min(1, .)                   */
        vmaxsd    %xmm15, %xmm0, %xmm0     /* f = max(0, .)               */
        vsubsd    %xmm2, %xmm10, %xmm1     /* 0.75 - z                    */
        vaddsd    %xmm1, %xmm1, %xmm1      /* /(0.75-0.25) == *2          */
        vminsd    %xmm12, %xmm1, %xmm1     /* min(1, .)                   */
        vmaxsd    %xmm1, %xmm0, %xmm0      /* f_if = max(f, .)            */
        vmovsd    64(\r), %xmm1            /* u[j+1]                      */
        vmovsd    -48(\r), %xmm2           /* u[j-1]                      */
        vcmpltsd  %xmm2, %xmm1, %xmm1      /* mask = u[j+1] < u[j-1]      */
        vblendvpd %xmm1, %xmm0, %xmm12, %xmm0  /* mask ? f_if : 1.0      */
        .endm

spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* ---- load loop-invariant constants ---- */
        vmovsd  .LC085(%rip), %xmm8        /* 0.85                        */
        vmovsd  .LC075(%rip), %xmm10       /* 0.75                        */
        vsubsd  %xmm10, %xmm8, %xmm9       /* exact 0.85-0.75             */
        vmovsd  .LC1(%rip), %xmm12         /* 1.0                         */
        vmovsd  .LCtiny(%rip), %xmm13      /* 1e-99                       */
        vmovupd .LCabs(%rip), %xmm14       /* 0x7fff... abs mask          */
        vxorpd  %xmm15, %xmm15, %xmm15     /* 0.0                         */

        /* ---- prime the sliding window: f(-1), f(0) ---- */
        leaq    112(%rsi), %rax            /* j = -1 : q + 56*2           */
        FCALC   %rax
        vmovapd %xmm0, %xmm5               /* fprev = f(i-1)              */
        addq    $56, %rax                  /* j = 0                       */
        FCALC   %rax
        vmovapd %xmm0, %xmm6               /* fcur  = f(i)                */

        .p2align 4
.Lloop:
        addq    $56, %rax                  /* j = i+1                     */
        FCALC   %rax                       /* xmm0 = f(i+1)               */

        vmovapd %xmm12, %xmm1              /* m = 1                       */
        vminsd  %xmm5, %xmm1, %xmm1        /* m = min(m, f(i-1))          */
        vminsd  %xmm6, %xmm1, %xmm1        /* m = min(m, f(i))            */
        vminsd  %xmm0, %xmm1, %xmm1        /* m = min(m, f(i+1))          */
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rdx

        vmovapd %xmm6, %xmm5               /* shift window                */
        vmovapd %xmm0, %xmm6

        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .balign 16
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC085:
        .quad   0x3feb333333333333         /* 0.85                        */
.LC075:
        .quad   0x3fe8000000000000         /* 0.75                        */
.LC1:
        .quad   0x3ff0000000000000         /* 1.0                         */
.LCtiny:
        .double 1e-99
        .section .note.GNU-stack,"",@progbits
