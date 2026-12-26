/* ---------------------------------------------------------------------------
   spark_weno -- fifth-order WENO-Z reconstruction of a 7-variable primitive
   state at the left and right faces of every cell.

   void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres, double *qm, double *qp)

   System V AMD64 argument mapping:
     n          -> rdi
     q          -> rsi
     flat       -> rdx
     smalldens  -> xmm0
     smallpres  -> xmm1
     qm         -> rcx
     qp         -> r8

   For cell i the stencil s0..s4 (cells i-2..i+2) of variable v is
   q[7*(j+2)+v] of cells i-2..i+2, i.e. q[7*i+v] plus one full cell
   (7 doubles = 56 bytes) per stencil step.  The r12 pointer therefore
   walks q with the same 7-doubles-per-cell / 1-double-per-variable
   layout as qm/qp: s0 of variable v of cell i is at byte offset
   56*i + 8*v from q.
--------------------------------------------------------------------------- */
    .text
    .globl  spark_weno
    .type   spark_weno, @function
    .p2align 4
spark_weno:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp               /* keeps rsp 16-byte aligned */

    vmovsd  %xmm0, (%rsp)           /* save smalldens */
    vmovsd  %xmm1, 8(%rsp)          /* save smallpres */

    mov     %rdi, %r14              /* cell counter (n) */
    mov     %rsi, %r12              /* q: s0 of current variable */
    mov     %rdx, %r13              /* flat */
    mov     %rcx, %rbp              /* qm: current variable slot */
    mov     %r8,  %rbx              /* qp: current variable slot */

.Lcell_loop:
    mov     $7, %r15                /* 7 variables per cell */

.Lvar_loop:
/* ------------------------- load stencil s0..s4 ----------------------------
   each stencil point is one cell (7 doubles = 56 bytes) away from s0 */
    vmovsd  (%r12),      %xmm0      /* s0 */
    vmovsd  56(%r12),    %xmm1      /* s1 */
    vmovsd  112(%r12),   %xmm2      /* s2  (cell i) */
    vmovsd  168(%r12),   %xmm3      /* s3 */
    vmovsd  224(%r12),   %xmm4      /* s4 */

/* ------------------------- b1 = 13/12*(s0-2*s1+s2)^2
/*                    + 1/4 *(s0-4*s1+3*s2)^2 -------------------------------- */
    vaddsd  %xmm1, %xmm1, %xmm5     /* 2*s1 */
    vsubsd  %xmm5, %xmm0, %xmm5     /* s0 - 2*s1 */
    vaddsd  %xmm2, %xmm5, %xmm5     /* + s2 */
    vmulsd  %xmm5, %xmm5, %xmm5     /* ^2 */
    vaddsd  %xmm1, %xmm1, %xmm6     /* 2*s1 */
    vaddsd  %xmm6, %xmm6, %xmm6     /* 4*s1 */
    vsubsd  %xmm6, %xmm0, %xmm6     /* s0 - 4*s1 */
    vaddsd  %xmm2, %xmm2, %xmm7     /* 2*s2 */
    vaddsd  %xmm2, %xmm7, %xmm7     /* 3*s2 */
    vaddsd  %xmm7, %xmm6, %xmm6     /* s0 - 4*s1 + 3*s2 */
    vmulsd  %xmm6, %xmm6, %xmm6     /* ^2 */
    vmulsd  .Lc1312(%rip), %xmm5, %xmm5
    vmulsd  .Lc025(%rip),  %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8     /* b1 */

/* ------------------------- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ------- */
    vaddsd  %xmm2, %xmm2, %xmm5     /* 2*s2 */
    vsubsd  %xmm5, %xmm1, %xmm5     /* s1 - 2*s2 */
    vaddsd  %xmm3, %xmm5, %xmm5     /* + s3 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm1, %xmm6     /* s1 - s3 */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lc1312(%rip), %xmm5, %xmm5
    vmulsd  .Lc025(%rip),  %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9     /* b2 */

/* ------------------------- b3 = 13/12*(s2-2*s3+s4)^2
/*                    + 1/4 *(3*s2-4*s3+s4)^2 -------------------------------- */
    vaddsd  %xmm3, %xmm3, %xmm5     /* 2*s3 */
    vsubsd  %xmm5, %xmm2, %xmm5     /* s2 - 2*s3 */
    vaddsd  %xmm4, %xmm5, %xmm5     /* + s4 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm2, %xmm6     /* 2*s2 */
    vaddsd  %xmm2, %xmm6, %xmm6     /* 3*s2 */
    vaddsd  %xmm3, %xmm3, %xmm7     /* 2*s3 */
    vaddsd  %xmm7, %xmm7, %xmm7     /* 4*s3 */
    vsubsd  %xmm7, %xmm6, %xmm6     /* 3*s2 - 4*s3 */
    vaddsd  %xmm4, %xmm6, %xmm6     /* + s4 */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lc1312(%rip), %xmm5, %xmm5
    vmulsd  .Lc025(%rip),  %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm10    /* b3 */

/* ------------------------- tau = abs(b1 - b3) ------------------------------ */
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  .Labs(%rip), %xmm11, %xmm11     /* tau */

/* ------------------- right-face weights: 0.1*c1, 0.6*c2, 0.3*c3 ------------ */
    vaddsd  .Leps(%rip), %xmm8,  %xmm5      /* b1 + 1e-36 */
    vdivsd  %xmm5, %xmm11, %xmm5            /* tau / (b1+eps) */
    vaddsd  .Lone(%rip), %xmm5,  %xmm5      /* c1 */
    vmulsd  .Lp1(%rip),  %xmm5,  %xmm12     /* w1 = 0.1*c1 */
    vaddsd  .Leps(%rip), %xmm9,  %xmm5
    vdivsd  %xmm5, %xmm11, %xmm5
    vaddsd  .Lone(%rip), %xmm5,  %xmm5      /* c2 */
    vmulsd  .Lp6(%rip),  %xmm5,  %xmm13     /* w2 = 0.6*c2 */
    vaddsd  .Leps(%rip), %xmm10, %xmm5
    vdivsd  %xmm5, %xmm11, %xmm5
    vaddsd  .Lone(%rip), %xmm5,  %xmm5      /* c3 */
    vmulsd  .Lp3(%rip),  %xmm5,  %xmm14     /* w3 = 0.3*c3 */
    vaddsd  %xmm13, %xmm12, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15          /* wsum */

/* ------------------- left-face weights: 0.3*c1, 0.6*c2, 0.1*c3 ------------- */
    vaddsd  .Leps(%rip), %xmm8,  %xmm5
    vdivsd  %xmm5, %xmm11, %xmm5
    vaddsd  .Lone(%rip), %xmm5,  %xmm5
    vmulsd  .Lp3(%rip),  %xmm5,  %xmm5      /* u1 = 0.3*c1 */
    vaddsd  .Leps(%rip), %xmm9,  %xmm6
    vdivsd  %xmm6, %xmm11, %xmm6
    vaddsd  .Lone(%rip), %xmm6,  %xmm6
    vmulsd  .Lp6(%rip),  %xmm6,  %xmm6      /* u2 = 0.6*c2 */
    vaddsd  .Leps(%rip), %xmm10, %xmm7
    vdivsd  %xmm7, %xmm11, %xmm7
    vaddsd  .Lone(%rip), %xmm7,  %xmm7
    vmulsd  .Lp1(%rip),  %xmm7,  %xmm7      /* u3 = 0.1*c3 */
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8             /* usum */

/* ------------------- right face --------------------------------------------
/* acc = w1*r1 + w2*r2 + w3*r3 (candidates carry their 1/6 factor);            */
/* qp_raw = acc / wsum                                                        */
    vaddsd  %xmm0, %xmm0, %xmm10            /* 2*s0 */
    vmulsd  .Lc7(%rip),  %xmm1,  %xmm9      /* 7*s1 */
    vsubsd  %xmm9, %xmm10, %xmm10           /* 2*s0 - 7*s1 */
    vmulsd  .Lc11(%rip), %xmm2,  %xmm9      /* 11*s2 */
    vaddsd  %xmm9, %xmm10, %xmm10           /* + 11*s2 */
    vdivsd  .Lc6(%rip),  %xmm10, %xmm10     /* r1 */
    vmulsd  %xmm10, %xmm12, %xmm9           /* w1*r1 */

    vmulsd  .Lc5(%rip),  %xmm2,  %xmm10     /* 5*s2 */
    vsubsd  %xmm1, %xmm10, %xmm10           /* -s1 + 5*s2 */
    vaddsd  %xmm3, %xmm3, %xmm11            /* 2*s3 */
    vaddsd  %xmm11, %xmm10, %xmm10          /* + 2*s3 */
    vdivsd  .Lc6(%rip),  %xmm10, %xmm10     /* r2 */
    vmulsd  %xmm10, %xmm13, %xmm10          /* w2*r2 */
    vaddsd  %xmm10, %xmm9, %xmm9

    vaddsd  %xmm2, %xmm2, %xmm10            /* 2*s2 */
    vmulsd  .Lc5(%rip),  %xmm3,  %xmm11     /* 5*s3 */
    vaddsd  %xmm11, %xmm10, %xmm10          /* + 5*s3 */
    vsubsd  %xmm4, %xmm10, %xmm10           /* - s4 */
    vdivsd  .Lc6(%rip),  %xmm10, %xmm10     /* r3 */
    vmulsd  %xmm10, %xmm14, %xmm10          /* w3*r3 */
    vaddsd  %xmm10, %xmm9, %xmm9
    vdivsd  %xmm15, %xmm9, %xmm9            /* raw right value */
    vmovsd  %xmm9, (%rbx)

/* ------------------- left face ---------------------------------------------
/* acc = u1*l1 + u2*l2 + u3*l3 ;  qm_raw = acc / usum                         */
    vmulsd  .Lc5(%rip),  %xmm1,  %xmm10     /* 5*s1 */
    vsubsd  %xmm0, %xmm10, %xmm10           /* -s0 + 5*s1 */
    vaddsd  %xmm2, %xmm2, %xmm11            /* 2*s2 */
    vaddsd  %xmm11, %xmm10, %xmm10          /* + 2*s2 */
    vdivsd  .Lc6(%rip),  %xmm10, %xmm10     /* l1 */
    vmulsd  %xmm10, %xmm5, %xmm9            /* u1*l1 */

    vaddsd  %xmm1, %xmm1, %xmm11            /* 2*s1 */
    vmulsd  .Lc5(%rip),  %xmm2,  %xmm10     /* 5*s2 */
    vaddsd  %xmm10, %xmm11, %xmm11          /* 2*s1 + 5*s2 */
    vsubsd  %xmm3, %xmm11, %xmm11           /* - s3 */
    vdivsd  .Lc6(%rip),  %xmm11, %xmm11     /* l2 */
    vmulsd  %xmm11, %xmm6, %xmm10           /* u2*l2 */
    vaddsd  %xmm10, %xmm9, %xmm9

    vmulsd  .Lc11(%rip), %xmm2,  %xmm10     /* 11*s2 */
    vmulsd  .Lc7(%rip),  %xmm3,  %xmm11     /* 7*s3 */
    vsubsd  %xmm11, %xmm10, %xmm10          /* 11*s2 - 7*s3 */
    vaddsd  %xmm4, %xmm4, %xmm11            /* 2*s4 */
    vaddsd  %xmm11, %xmm10, %xmm10          /* + 2*s4 */
    vdivsd  .Lc6(%rip),  %xmm10, %xmm10     /* l3 */
    vmulsd  %xmm10, %xmm7, %xmm10           /* u3*l3 */
    vaddsd  %xmm10, %xmm9, %xmm9
    vdivsd  %xmm8, %xmm9, %xmm9             /* raw left value */
    vmovsd  %xmm9, (%rbp)

/* ------------------- mix each face with the cell value ---------------------
/* face = flat[i]*face + (1 - flat[i])*s2                                     */
    vmovsd  (%r13), %xmm0                   /* flat[i] */
    vmovsd  .Lone(%rip), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1             /* 1 - flat[i] */

    vmulsd  %xmm2, %xmm1, %xmm5             /* (1-flat) * s2 */
    vmulsd  (%rbp), %xmm0, %xmm3            /* flat * raw left */
    vaddsd  %xmm5, %xmm3, %xmm3             /* mixed left */

    vmulsd  %xmm2, %xmm1, %xmm5             /* (1-flat) * s2 */
    vmulsd  (%rbx), %xmm0, %xmm4            /* flat * raw right */
    vaddsd  %xmm5, %xmm4, %xmm4             /* mixed right */

/* ------------------- monotonicity fallback ---------------------------------
/* if (right - s2)*(s2 - left) <= 0 : both faces = s2                         */
    vsubsd  %xmm2, %xmm4, %xmm5             /* right - s2 */
    vsubsd  %xmm3, %xmm2, %xmm6             /* s2 - left */
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vcomisd %xmm6, %xmm5
    jbe     .Lface_flat
    vmovsd  %xmm3, (%rbp)
    vmovsd  %xmm4, (%rbx)
    jmp     .Lface_done
.Lface_flat:
    vmovsd  %xmm2, (%rbp)
    vmovsd  %xmm2, (%rbx)
.Lface_done:

    add     $8, %r12
    add     $8, %rbp
    add     $8, %rbx
    dec     %r15
    jnz     .Lvar_loop

/* ------------------- density / pressure floors -----------------------------
/* At this point rbp and rbx point to the first variable slot of the next     */
/* cell, i.e. the current cell's slots are at -56 (density, var 0) and        */
/* -24 (pressure, var 4).                                                     */
    vmovsd  (%rsp),  %xmm0                  /* smalldens */
    vmovsd  8(%rsp), %xmm1                  /* smallpres */

    vmovsd  -56(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, -56(%rbp)
    vmovsd  -24(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, -24(%rbp)

    vmovsd  -56(%rbx), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, -56(%rbx)
    vmovsd  -24(%rbx), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, -24(%rbx)

    add     $8, %r13
    dec     %r14
    jnz     .Lcell_loop

    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   spark_weno, .-spark_weno

/* ---------------------------------------------------------------------------
   Constants
--------------------------------------------------------------------------- */
    .section .rodata
    .align 16
.Labs:                                  /* abs mask for vandpd */
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lc1312:
    .double 1.08333333333333333333         /* 13/12 */
.Lc025:
    .double 0.25                           /* 1/4 */
.Leps:
    .double 1e-36
.Lone:
    .double 1.0
.Lp1:
    .double 0.1
.Lp6:
    .double 0.6
.Lp3:
    .double 0.3
.Lc5:
    .double 5.0
.Lc6:
    .double 6.0
.Lc7:
    .double 7.0
.Lc11:
    .double 11.0

    .section .note.GNU-stack,"",@progbits
