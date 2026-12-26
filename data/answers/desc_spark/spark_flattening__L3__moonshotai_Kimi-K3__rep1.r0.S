/* void spark_flattening(long n, const double *q, double *flat)
 *
 * n -> %rdi, q -> %rsi, flat -> %rdx
 * Cell i occupies q[7*(i+3) .. 7*(i+3)+6]; fields:
 *   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 e
 * cell stride = 7 doubles = 56 bytes.
 *
 * For output i, j in {i-1, i, i+1}; with %rax pointing at cell j:
 *   p(j-2) at -80,  p(j-1) at -24,  p(j) at 32,
 *   p(j+1) at  88,  p(j+2) at 144,
 *   u(j-1) at -48,  u(j+1) at  64,  gamma(j) at 40.
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* Compute flat value for the j whose cell starts at %rax + \off.
 * Result in %xmm3; clobbers %xmm0-%xmm6. */
.macro VAL off
    vmovsd   88+\off(%rax), %xmm0      /* p(j+1)            */
    vsubsd   -24+\off(%rax), %xmm0, %xmm0
    vandpd   %xmm15, %xmm0, %xmm0      /* d = |p(j+1)-p(j-1)| */
    vmovsd   144+\off(%rax), %xmm1     /* p(j+2)            */
    vsubsd   -80+\off(%rax), %xmm1, %xmm1
    vandpd   %xmm15, %xmm1, %xmm1      /* |p(j+2)-p(j-2)|   */
    vmaxsd   %xmm14, %xmm1, %xmm1      /* den >= 1e-99      */
    vdivsd   %xmm1, %xmm0, %xmm2       /* beta              */
    vsubsd   %xmm2, %xmm13, %xmm3      /* 0.85 - beta       */
    vdivsd   %xmm12, %xmm3, %xmm3      /* / (0.85 - 0.75)   */
    vmaxsd   %xmm8, %xmm3, %xmm3       /* clamp to [0,1]    */
    vminsd   %xmm9, %xmm3, %xmm3
    vmovsd   40+\off(%rax), %xmm4      /* gamma(j)          */
    vmulsd   32+\off(%rax), %xmm4, %xmm4 /* gamma * p(j)    */
    vdivsd   %xmm4, %xmm0, %xmm5       /* z                 */
    vsubsd   %xmm5, %xmm11, %xmm6      /* 0.75 - z          */
    vdivsd   %xmm10, %xmm6, %xmm6      /* / (0.75 - 0.25)   */
    vminsd   %xmm9, %xmm6, %xmm6       /* cap at 1          */
    vmaxsd   %xmm6, %xmm3, %xmm3       /* candidate         */
    vmovsd   64+\off(%rax), %xmm0      /* u(j+1)            */
    vcmpltsd -48+\off(%rax), %xmm0, %xmm0 /* u(j+1)<u(j-1)? */
    vandpd   %xmm0, %xmm3, %xmm3       /* candidate & mask  */
    vandnpd  %xmm9, %xmm0, %xmm0       /* ~mask & 1.0       */
    vorpd    %xmm0, %xmm3, %xmm3       /* val(j)            */
.endm

spark_flattening:
    vpcmpeqw %xmm15, %xmm15, %xmm15
    vpsrlq   $1, %xmm15, %xmm15        /* 0x7fffffffffffffff */
    vmovsd   .LCeps(%rip), %xmm14      /* 1e-99             */
    vmovsd   .LC085(%rip), %xmm13      /* 0.85              */
    vmovsd   .LC075(%rip), %xmm11      /* 0.75              */
    vmovsd   .LC05(%rip),  %xmm10      /* 0.5               */
    vmovsd   .LC1(%rip),   %xmm9       /* 1.0               */
    vxorpd   %xmm8, %xmm8, %xmm8       /* 0.0               */
    vsubsd   %xmm11, %xmm13, %xmm12    /* 0.85 - 0.75       */
    leaq     112(%rsi), %rax           /* cell -1 (j = i-1, i = 0) */
    movq     %rdi, %rcx
.Lloop:
    VAL 0                              /* j = i-1           */
    vmovaps  %xmm3, %xmm7
    VAL 56                             /* j = i             */
    vminsd   %xmm3, %xmm7, %xmm7
    VAL 112                            /* j = i+1           */
    vminsd   %xmm3, %xmm7, %xmm7
    vmovsd   %xmm7, (%rdx)             /* flat[i]           */
    addq     $56, %rax
    addq     $8, %rdx
    subq     $1, %rcx
    jne      .Lloop
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.LCeps: .double 1e-99
.LC085: .double 0.85
.LC075: .double 0.75
.LC05:  .double 0.5
.LC1:   .double 1.0

    .section .note.GNU-stack,"",@progbits
