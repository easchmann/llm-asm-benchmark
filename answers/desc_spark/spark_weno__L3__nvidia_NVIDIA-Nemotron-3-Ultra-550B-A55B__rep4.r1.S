/* 
 * spark_weno: Fifth-order WENO-Z reconstruction for 7 variables per cell.
 * Scalar AVX2 implementation.
 */

.section .rodata
.align 32
c13_12:     .double 1.0833333333333333   /* 13/12 */
c1_4:       .double 0.25                  /* 1/4 */
c1_6:       .double 0.16666666666666666   /* 1/6 */
eps:        .double 1e-36
one:        .double 1.0
p0_1:       .double 0.1
p0_6:       .double 0.6
p0_3:       .double 0.3
two:        .double 2.0
three:      .double 3.0
four:       .double 4.0
five:       .double 5.0
seven:      .double 7.0
eleven:     .double 11.0
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF    /* for absolute value */

.section .text
.globl spark_weno
.type spark_weno, @function

/* Macro for computing one variable.
 * Arguments:
 *   \voff = v*8 (byte offset of variable within cell)
 *   \idx  = 0..6 (for unique labels)
 * Registers used (preserved across macro):
 *   %r10 = cell_base (q + i*56)
 *   %r11 = qm_ptr (qm + i*56)
 *   %r9  = qp_ptr (qp + i*56)
 *   %xmm5 = flat[i]
 *   %xmm8 = 13/12, %xmm9 = 1/4, %xmm10 = 1/6, %xmm11 = eps, %xmm12 = 1.0
 *   %xmm13 = 0.1, %xmm14 = 0.6, %xmm15 = 0.3
 * Stack frame (relative to %rsp after prologue sub $160):
 *   0: smalldens, 8: smallpres
 *   32: b1, 40: b2, 48: b3, 56: tau
 *   64: c1, 72: c2, 80: c3
 *   88: w1_r, 96: w2_r, 104: w3_r
 *   112: cr1/right/cl1, 120: cr2/w1_l/cl2, 128: cr3/w2_l/cl3, 136: w3_l, 144: left
 */
.macro COMPUTE_VAR voff idx
    /* Load s0..s4 */
    vmovsd \voff+0(%r10), %xmm0       /* s0 */
    vmovsd \voff+56(%r10), %xmm1      /* s1 */
    vmovsd \voff+112(%r10), %xmm2     /* s2 */
    vmovsd \voff+168(%r10), %xmm3     /* s3 */
    vmovsd \voff+224(%r10), %xmm4     /* s4 */

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    vmovapd %xmm1, %xmm6
    vaddsd %xmm6, %xmm6               /* 2*s1 */
    vsubsd %xmm6, %xmm0, %xmm6        /* s0 - 2*s1 */
    vaddsd %xmm2, %xmm6               /* tmp1 = s0-2*s1+s2 */
    vmovapd %xmm1, %xmm7
    vmulsd four(%rip), %xmm7, %xmm7   /* 4*s1 */
    vsubsd %xmm7, %xmm0, %xmm7        /* s0 - 4*s1 */
    vmulsd three(%rip), %xmm2, %xmm0  /* 3*s2 (overwrite s0) */
    vaddsd %xmm0, %xmm7               /* tmp2 = s0-4*s1+3*s2 */
    vmulsd %xmm6, %xmm6, %xmm6        /* tmp1^2 */
    vmulsd %xmm7, %xmm7, %xmm7        /* tmp2^2 */
    vmulsd %xmm8, %xmm6, %xmm6        /* *13/12 */
    vmulsd %xmm9, %xmm7, %xmm7        /* *1/4 */
    vaddsd %xmm7, %xmm6, %xmm6        /* b1 */
    vmovsd %xmm6, 32(%rsp)            /* store b1 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    vmovapd %xmm2, %xmm6
    vaddsd %xmm6, %xmm6               /* 2*s2 */
    vsubsd %xmm6, %xmm1, %xmm6        /* s1 - 2*s2 */
    vaddsd %xmm3, %xmm6               /* tmp1 = s1-2*s2+s3 */
    vsubsd %xmm3, %xmm1, %xmm7        /* tmp2 = s1 - s3 */
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm9, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6        /* b2 */
    vmovsd %xmm6, 40(%rsp)            /* store b2 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    vmovapd %xmm3, %xmm6
    vaddsd %xmm6, %xmm6               /* 2*s3 */
    vsubsd %xmm6, %xmm2, %xmm6        /* s2 - 2*s3 */
    vaddsd %xmm4, %xmm6               /* tmp1 = s2-2*s3+s4 */
    vmulsd three(%rip), %xmm2, %xmm7  /* 3*s2 */
    vmulsd four(%rip), %xmm3, %xmm0   /* 4*s3 (overwrite s0) */
    vsubsd %xmm0, %xmm7, %xmm7        /* 3*s2 - 4*s3 */
    vaddsd %xmm4, %xmm7               /* tmp2 = 3*s2-4*s3+s4 */
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm9, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6        /* b3 */
    vmovsd %xmm6, 48(%rsp)            /* store b3 */

    /* tau = |b1 - b3| */
    vmovsd 32(%rsp), %xmm6            /* b1 */
    vsubsd 48(%rsp), %xmm6, %xmm6     /* b1 - b3 */
    vandpd abs_mask(%rip), %xmm6, %xmm6
    vmovsd %xmm6, 56(%rsp)            /* tau */

    /* c1 = 1 + tau/(b1+eps) */
    vmovsd 32(%rsp), %xmm7            /* b1 */
    vaddsd %xmm11, %xmm7, %xmm7       /* b1+eps */
    vmovsd 56(%rsp), %xmm6            /* tau */
    vdivsd %xmm7, %xmm6, %xmm6        /* tau/(b1+eps) */
    vaddsd %xmm12, %xmm6, %xmm6       /* +1 */
    vmovsd %xmm6, 64(%rsp)            /* c1 */

    /* c2 = 1 + tau/(b2+eps) */
    vmovsd 40(%rsp), %xmm7            /* b2 */
    vaddsd %xmm11, %xmm7, %xmm7
    vmovsd 56(%rsp), %xmm6            /* tau */
    vdivsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm12, %xmm6, %xmm6
    vmovsd %xmm6, 72(%rsp)            /* c2 */

    /* c3 = 1 + tau/(b3+eps) */
    vmovsd 48(%rsp), %xmm7            /* b3 */
    vaddsd %xmm11, %xmm7, %xmm7
    vmovsd 56(%rsp), %xmm6            /* tau */
    vdivsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm12, %xmm6, %xmm6
    vmovsd %xmm6, 80(%rsp)            /* c3 */

    /* Right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
    vmovsd 64(%rsp), %xmm6            /* c1 */
    vmulsd %xmm13, %xmm6, %xmm6       /* 0.1*c1 */
    vmovsd %xmm6, 88(%rsp)            /* w1_r */
    vmovsd 72(%rsp), %xmm6            /* c2 */
    vmulsd %xmm14, %xmm6, %xmm6       /* 0.6*c2 */
    vmovsd %xmm6, 96(%rsp)            /* w2_r */
    vmovsd 80(%rsp), %xmm6            /* c3 */
    vmulsd %xmm15, %xmm6, %xmm6       /* 0.3*c3 */
    vmovsd %xmm6, 104(%rsp)           /* w3_r */
    /* Normalize */
    vmovsd 88(%rsp), %xmm6
    vaddsd 96(%rsp), %xmm6, %xmm6
    vaddsd 104(%rsp), %xmm6, %xmm6    /* sum in xmm6 */
    vmovsd 88(%rsp), %xmm7
    vdivsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, 88(%rsp)            /* w1_r norm */
    vmovsd 96(%rsp), %xmm7
    vdivsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, 96(%rsp)            /* w2_r norm */
    vmovsd 104(%rsp), %xmm7
    vdivsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, 104(%rsp)           /* w3_r norm */

    /* Right candidates (reload s0 which was overwritten) */
    vmovsd \voff+0(%r10), %xmm0       /* s0 */
    /* s1..s4 still in xmm1..xmm4 */
    /* cr1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vmovapd %xmm0, %xmm6
    vaddsd %xmm6, %xmm6               /* 2*s0 */
    vmulsd seven(%rip), %xmm1, %xmm7  /* 7*s1 */
    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd eleven(%rip), %xmm2, %xmm7 /* 11*s2 */
    vaddsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm10, %xmm6, %xmm6       /* /6 */
    vmovsd %xmm6, 112(%rsp)           /* cr1 */
    /* cr2 = (-s1 + 5*s2 + 2*s3)/6 */
    vxorpd %xmm7, %xmm7, %xmm7        /* zero */
    vsubsd %xmm1, %xmm7, %xmm7        /* -s1 */
    vmulsd five(%rip), %xmm2, %xmm6   /* 5*s2 */
    vaddsd %xmm6, %xmm7, %xmm7
    vaddsd %xmm3, %xmm3, %xmm6        /* 2*s3 */
    vaddsd %xmm6, %xmm7, %xmm7
    vmulsd %xmm10, %xmm7, %xmm7       /* /6 */
    vmovsd %xmm7, 120(%rsp)           /* cr2 */
    /* cr3 = (2*s2 + 5*s3 - s4)/6 */
    vaddsd %xmm2, %xmm2, %xmm6        /* 2*s2 */
    vmulsd five(%rip), %xmm3, %xmm7   /* 5*s3 */
    vaddsd %xmm7, %xmm6, %xmm6
    vsubsd %xmm4, %xmm6, %xmm6
    vmulsd %xmm10, %xmm6, %xmm6       /* /6 */
    vmovsd %xmm6, 128(%rsp)           /* cr3 */
    /* right = w1*cr1 + w2*cr2 + w3*cr3 */
    vmovsd 88(%rsp), %xmm6            /* w1_r */
    vmulsd 112(%rsp), %xmm6, %xmm6
    vmovsd 96(%rsp), %xmm7            /* w2_r */
    vmulsd 120(%rsp), %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd 104(%rsp), %xmm7           /* w3_r */
    vmulsd 128(%rsp), %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, 112(%rsp)           /* RIGHT_VAL */

    /* Left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    vmovsd 64(%rsp), %xmm6            /* c1 */
    vmulsd %xmm15, %xmm6, %xmm6       /* 0.3*c1 */
    vmovsd %xmm6, 120(%rsp)           /* w1_l */
    vmovsd 72(%rsp), %xmm6            /* c2 */
    vmulsd %xmm14, %xmm6, %xmm6       /* 0.6*c2 */
    vmovsd %xmm6, 128(%rsp)           /* w2_l */
    vmovsd 80(%rsp), %xmm6            /* c3 */
    vmulsd %xmm13, %xmm6, %xmm6       /* 0.1*c3 */
    vmovsd %xmm6, 136(%rsp)           /* w3_l */
    /* Normalize */
    vmovsd 120(%rsp), %xmm6
    vaddsd 128(%rsp), %xmm6, %xmm6
    vaddsd 136(%rsp), %xmm6, %xmm6    /* sum in xmm6 */
    vmovsd 120(%rsp), %xmm7
    vdivsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, 120(%rsp)           /* w1_l norm */
    vmovsd 128(%rsp), %xmm7
    vdivsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, 128(%rsp)           /* w2_l norm */
    vmovsd 136(%rsp), %xmm7
    vdivsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, 136(%rsp)           /* w3_l norm */

    /* Left candidates (s0..s4 in xmm0..xmm4) */
    /* cl1 = (-s0 + 5*s1 + 2*s2)/6 */
    vxorpd %xmm6, %xmm6, %xmm6
    vsubsd %xmm0, %xmm6, %xmm6        /* -s0 */
    vmulsd five(%rip), %xmm1, %xmm7   /* 5*s1 */
    vaddsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm2, %xmm2, %xmm7        /* 2*s2 */
    vaddsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm10, %xmm6, %xmm6       /* /6 */
    vmovsd %xmm6, 112(%rsp)           /* cl1 (reuse cr1 slot) */
    /* cl2 = (2*s1 + 5*s2 - s3)/6 */
    vaddsd %xmm1, %xmm1, %xmm6        /* 2*s1 */
    vmulsd five(%rip), %xmm2, %xmm7   /* 5*s2 */
    vaddsd %xmm7, %xmm6, %xmm6
    vsubsd %xmm3, %xmm6, %xmm6
    vmulsd %xmm10, %xmm6, %xmm6       /* /6 */
    vmovsd %xmm6, 120(%rsp)           /* cl2 (reuse w1_l slot) */
    /* cl3 = (11*s2 - 7*s3 + 2*s4)/6 */
    vmulsd eleven(%rip), %xmm2, %xmm6 /* 11*s2 */
    vmulsd seven(%rip), %xmm3, %xmm7  /* 7*s3 */
    vsubsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm4, %xmm4, %xmm7        /* 2*s4 */
    vaddsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm10, %xmm6, %xmm6       /* /6 */
    vmovsd %xmm6, 128(%rsp)           /* cl3 (reuse w2_l slot) */
    /* left = w1*cl1 + w2*cl2 + w3*cl3 */
    vmovsd 120(%rsp), %xmm6           /* w1_l */
    vmulsd 112(%rsp), %xmm6, %xmm6
    vmovsd 128(%rsp), %xmm7           /* w2_l */
    vmulsd 120(%rsp), %xmm7, %xmm7    /* cl2 at 120 */
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd 136(%rsp), %xmm7           /* w3_l */
    vmulsd 128(%rsp), %xmm7, %xmm7    /* cl3 at 128 */
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, 144(%rsp)           /* LEFT_VAL */

    /* Mix with cell value: face = flat*face + (1-flat)*s2 */
    vmovsd 144(%rsp), %xmm6           /* left */
    vmovsd 112(%rsp), %xmm7           /* right */
    vmovapd %xmm5, %xmm0              /* flat */
    vsubsd %xmm0, %xmm12, %xmm0       /* 1-flat (xmm12=1.0) */
    /* left = flat*left + (1-flat)*s2 */
    vmulsd %xmm5, %xmm6, %xmm6
    vmulsd %xmm0, %xmm2, %xmm?        /* need temp, use xmm7? xmm7 holds right. Use xmm0 for (1-flat)*s2? */
    vmulsd %xmm0, %xmm2, %xmm0        /* (1-flat)*s2 in xmm0 */
    vaddsd %xmm0, %xmm6, %xmm6
    vmovsd %xmm6, 144(%rsp)           /* left mixed */
    /* right = flat*right + (1-flat)*s2 */
    vmulsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm0, %xmm7, %xmm7        /* xmm0 still (1-flat)*s2 */
    vmovsd %xmm7, 112(%rsp)           /* right mixed */

    /* Monotonicity fix: if (right-s2)*(s2-left) <= 0 -> left=right=s2 */
    vmovsd 112(%rsp), %xmm6           /* right */
    vsubsd %xmm2, %xmm6, %xmm6        /* right - s2 */
    vmovsd 144(%rsp), %xmm7           /* left */
    vsubsd %xmm7, %xmm2, %xmm7        /* s2 - left */
    vmulsd %xmm7, %xmm6, %xmm6        /* product */
    vxorpd %xmm7, %xmm7, %xmm7        /* zero */
    vucomisd %xmm7, %xmm6             /* compare product with 0 */
    jbe .mono_fix_\idx                /* if <=0 or unordered */
    jmp .mono_done_\idx
.mono_fix_\idx:
    vmovapd %xmm2, %xmm6              /* s2 */
    vmovapd %xmm2, %xmm7
    vmovsd %xmm6, 112(%rsp)           /* right = s2 */
    vmovsd %xmm7, 144(%rsp)           /* left = s2 */
.mono_done_\idx:

    /* Store to qm, qp */
    vmovsd 144(%rsp), %xmm6           /* left */
    vmovsd %xmm6, \voff(%r11)         /* qm[7*i+v] */
    vmovsd 112(%rsp), %xmm6           /* right */
    vmovsd %xmm6, \voff(%r9)          /* qp[7*i+v] */
.endm

spark_weno:
    /* Prologue */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $160, %rsp            /* Stack frame: 160 bytes aligned */

    /* Arguments:
     *   RDI = n
     *   RSI = q
     *   RDX = flat
     *   XMM0 = smalldens
     *   XMM1 = smallpres
     *   RCX = qm
     *   R8  = qp
     */
    mov %rdi, %rbx            /* n (loop bound) kept in RBX? No, RBX is callee-saved, use for index. */
    /* Actually, keep n in RDI (caller-saved, ok), index in RBX. */
    mov %rsi, %r12            /* q base */
    mov %rdx, %r13            /* flat base */
    mov %rcx, %r14            /* qm base */
    mov %r8, %r15             /* qp base */

    /* Save smalldens, smallpres to stack */
    vmovsd %xmm0, 0(%rsp)     /* smalldens */
    vmovsd %xmm1, 8(%rsp)     /* smallpres */

    /* Load constants into XMM registers */
    vmovsd c13_12(%rip), %xmm8
    vmovsd c1_4(%rip), %xmm9
    vmovsd c1_6(%rip), %xmm10
    vmovsd eps(%rip), %xmm11
    vmovsd one(%rip), %xmm12
    vmovsd p0_1(%rip), %xmm13
    vmovsd p0_6(%rip), %xmm14
    vmovsd p0_3(%rip), %xmm15

    /* Main loop over cells i = 0 .. n-1 */
    xor %rbx, %rbx            /* i = 0 */
.loop_cell:
    cmp %rdi, %rbx            /* compare i with n */
    jge .end_loop

    /* Compute base pointers for this cell */
    imul $56, %rbx, %r10      /* i * 56 */
    add %r12, %r10            /* cell_base = q + i*56 */
    imul $56, %rbx, %r11
    add %r14, %r11            /* qm_ptr = qm + i*56 */
    imul $56, %rbx, %r9
    add %r15, %r9             /* qp_ptr = qp + i*56 */

    /* Load flat[i] */
    vmovsd (%r13, %rbx, 8), %xmm5

    /* Compute 7 variables (v=0..6, voff = v*8) */
    COMPUTE_VAR 0, 0
    COMPUTE_VAR 8, 1
    COMPUTE_VAR 16, 2
    COMPUTE_VAR 24, 3
    COMPUTE_VAR 32, 4
    COMPUTE_VAR 40, 5
    COMPUTE_VAR 48, 6

    /* Clamp density (v=0, offset 0) and pressure (v=4, offset 32) */
    /* Density left */
    vmovsd 0(%r11), %xmm0
    vmaxsd 0(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 0(%r11)
    /* Density right */
    vmovsd 0(%r9), %xmm0
    vmaxsd 0(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 0(%r9)
    /* Pressure left */
    vmovsd 32(%r11), %xmm0
    vmaxsd 8(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 32(%r11)
    /* Pressure right */
    vmovsd 32(%r9), %xmm0
    vmaxsd 8(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 32(%r9)

    /* Next cell */
    inc %rbx
    jmp .loop_cell

.end_loop:
    /* Epilogue */
    add $160, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_weno, .-spark_weno
