/* 
 * spark_weno: Fifth-order WENO-Z reconstruction for 7 variables per cell.
 * Corrected implementation with proper formulas and register management.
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
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_weno
.type spark_weno, @function

/*
 * Stack frame layout (160 bytes, 16-byte aligned):
 *   0-7:   smalldens
 *   8-15:  smallpres
 *   16-23: flat_val
 *   24-31: s2 (cell center value, reused per variable)
 *   32-39: b1
 *   40-47: b2
 *   48-55: b3
 *   56-63: tau
 *   64-71: c1
 *   72-79: c2
 *   80-87: c3
 *   88-95: w_sum (for normalization)
 *   96-103: right_val
 *   104-111: left_val
 *   112-119: tmp
 *   120-127: tmp2
 *   128-135: tmp3
 *   136-143: tmp4
 *   144-151: tmp5
 *   152-159: unused
 */

.macro LOAD_S0_S4 voff
    vmovsd \voff+0(%r10), %xmm0       /* s0 */
    vmovsd \voff+56(%r10), %xmm1      /* s1 */
    vmovsd \voff+112(%r10), %xmm2     /* s2 */
    vmovsd \voff+168(%r10), %xmm3     /* s3 */
    vmovsd \voff+224(%r10), %xmm4     /* s4 */
    vmovsd %xmm2, 24(%rsp)            /* save s2 */
.endm

.macro COMPUTE_B1
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    vaddsd %xmm1, %xmm1, %xmm5        /* 2*s1 */
    vsubsd %xmm5, %xmm0, %xmm5        /* s0 - 2*s1 */
    vaddsd %xmm2, %xmm5, %xmm5        /* s0 - 2*s1 + s2 */
    
    vmulsd four(%rip), %xmm1, %xmm6   /* 4*s1 */
    vsubsd %xmm6, %xmm0, %xmm6        /* s0 - 4*s1 */
    vmulsd three(%rip), %xmm2, %xmm7  /* 3*s2 */
    vaddsd %xmm7, %xmm6, %xmm6        /* s0 - 4*s1 + 3*s2 */
    
    vmulsd %xmm5, %xmm5, %xmm5        /* (..)^2 */
    vmulsd %xmm6, %xmm6, %xmm6        /* (..)^2 */
    vmulsd c13_12(%rip), %xmm5, %xmm5 /* *13/12 */
    vmulsd c1_4(%rip), %xmm6, %xmm6   /* *1/4 */
    vaddsd %xmm6, %xmm5, %xmm5        /* b1 */
    vmovsd %xmm5, 32(%rsp)
.endm

.macro COMPUTE_B2
    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    vaddsd %xmm2, %xmm2, %xmm5        /* 2*s2 */
    vsubsd %xmm5, %xmm1, %xmm5        /* s1 - 2*s2 */
    vaddsd %xmm3, %xmm5, %xmm5        /* s1 - 2*s2 + s3 */
    
    vsubsd %xmm3, %xmm1, %xmm6        /* s1 - s3 */
    
    vmulsd %xmm5, %xmm5, %xmm5
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd c13_12(%rip), %xmm5, %xmm5
    vmulsd c1_4(%rip), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5        /* b2 */
    vmovsd %xmm5, 40(%rsp)
.endm

.macro COMPUTE_B3
    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    vaddsd %xmm3, %xmm3, %xmm5        /* 2*s3 */
    vsubsd %xmm5, %xmm2, %xmm5        /* s2 - 2*s3 */
    vaddsd %xmm4, %xmm5, %xmm5        /* s2 - 2*s3 + s4 */
    
    vmulsd three(%rip), %xmm2, %xmm6  /* 3*s2 */
    vmulsd four(%rip), %xmm3, %xmm7   /* 4*s3 */
    vsubsd %xmm7, %xmm6, %xmm6        /* 3*s2 - 4*s3 */
    vaddsd %xmm4, %xmm6, %xmm6        /* 3*s2 - 4*s3 + s4 */
    
    vmulsd %xmm5, %xmm5, %xmm5
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd c13_12(%rip), %xmm5, %xmm5
    vmulsd c1_4(%rip), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5        /* b3 */
    vmovsd %xmm5, 48(%rsp)
.endm

.macro COMPUTE_TAU_C
    /* tau = |b1 - b3| */
    vmovsd 32(%rsp), %xmm5            /* b1 */
    vsubsd 48(%rsp), %xmm5, %xmm5     /* b1 - b3 */
    vandpd abs_mask(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 56(%rsp)            /* tau */

    /* c1 = 1 + tau/(b1+eps) */
    vmovsd 32(%rsp), %xmm6            /* b1 */
    vaddsd eps(%rip), %xmm6, %xmm6    /* b1+eps */
    vmovsd 56(%rsp), %xmm5            /* tau */
    vdivsd %xmm6, %xmm5, %xmm5
    vaddsd one(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 64(%rsp)            /* c1 */

    /* c2 = 1 + tau/(b2+eps) */
    vmovsd 40(%rsp), %xmm6            /* b2 */
    vaddsd eps(%rip), %xmm6, %xmm6
    vmovsd 56(%rsp), %xmm5            /* tau */
    vdivsd %xmm6, %xmm5, %xmm5
    vaddsd one(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 72(%rsp)            /* c2 */

    /* c3 = 1 + tau/(b3+eps) */
    vmovsd 48(%rsp), %xmm6            /* b3 */
    vaddsd eps(%rip), %xmm6, %xmm6
    vmovsd 56(%rsp), %xmm5            /* tau */
    vdivsd %xmm6, %xmm5, %xmm5
    vaddsd one(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 80(%rsp)            /* c3 */
.endm

.macro COMPUTE_RIGHT_WEIGHTS
    /* w1_r = 0.1*c1, w2_r = 0.6*c2, w3_r = 0.3*c3 */
    vmovsd 64(%rsp), %xmm5            /* c1 */
    vmulsd p0_1(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 88(%rsp)            /* w1_r */
    vmovsd 72(%rsp), %xmm5            /* c2 */
    vmulsd p0_6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 96(%rsp)            /* w2_r */
    vmovsd 80(%rsp), %xmm5            /* c3 */
    vmulsd p0_3(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 104(%rsp)           /* w3_r */

    /* normalize */
    vmovsd 88(%rsp), %xmm5
    vaddsd 96(%rsp), %xmm5, %xmm5
    vaddsd 104(%rsp), %xmm5, %xmm5    /* sum in xmm5 */
    vmovsd %xmm5, 88(%rsp)            /* save sum */
    
    vmovsd 88(%rsp), %xmm6            /* sum */
    vmovsd 88(%rsp), %xmm5            /* w1_r (overwritten) - reload from 88? no, 88 now has sum */
    /* Need to reload original weights */
    vmovsd 64(%rsp), %xmm5            /* c1 */
    vmulsd p0_1(%rip), %xmm5, %xmm5
    vdivsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 88(%rsp)            /* w1_r norm */
    
    vmovsd 72(%rsp), %xmm5            /* c2 */
    vmulsd p0_6(%rip), %xmm5, %xmm5
    vdivsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 96(%rsp)            /* w2_r norm */
    
    vmovsd 80(%rsp), %xmm5            /* c3 */
    vmulsd p0_3(%rip), %xmm5, %xmm5
    vdivsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 104(%rsp)           /* w3_r norm */
.endm

.macro COMPUTE_RIGHT_CANDIDATES
    /* cr1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vaddsd %xmm0, %xmm0, %xmm5        /* 2*s0 */
    vmulsd seven(%rip), %xmm1, %xmm6  /* 7*s1 */
    vsubsd %xmm6, %xmm5, %xmm5
    vmulsd eleven(%rip), %xmm2, %xmm6 /* 11*s2 */
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd c1_6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 112(%rsp)           /* cr1 */

    /* cr2 = (-s1 + 5*s2 + 2*s3)/6 */
    vxorpd %xmm5, %xmm5, %xmm5
    vsubsd %xmm1, %xmm5, %xmm5        /* -s1 */
    vmulsd five(%rip), %xmm2, %xmm6   /* 5*s2 */
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm3, %xmm3, %xmm6        /* 2*s3 */
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd c1_6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 120(%rsp)           /* cr2 */

    /* cr3 = (2*s2 + 5*s3 - s4)/6 */
    vaddsd %xmm2, %xmm2, %xmm5        /* 2*s2 */
    vmulsd five(%rip), %xmm3, %xmm6   /* 5*s3 */
    vaddsd %xmm6, %xmm5, %xmm5
    vsubsd %xmm4, %xmm5, %xmm5
    vmulsd c1_6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 128(%rsp)           /* cr3 */
.endm

.macro COMPUTE_RIGHT_VAL
    /* right = w1*cr1 + w2*cr2 + w3*cr3 */
    vmovsd 88(%rsp), %xmm5            /* w1_r */
    vmulsd 112(%rsp), %xmm5, %xmm5
    vmovsd 96(%rsp), %xmm6            /* w2_r */
    vmulsd 120(%rsp), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd 104(%rsp), %xmm6           /* w3_r */
    vmulsd 128(%rsp), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 96(%rsp)            /* right_val (store at 96) */
.endm

.macro COMPUTE_LEFT_WEIGHTS
    /* w1_l = 0.3*c1, w2_l = 0.6*c2, w3_l = 0.1*c3 */
    vmovsd 64(%rsp), %xmm5            /* c1 */
    vmulsd p0_3(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 88(%rsp)            /* w1_l */
    vmovsd 72(%rsp), %xmm5            /* c2 */
    vmulsd p0_6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 96(%rsp)            /* w2_l */
    vmovsd 80(%rsp), %xmm5            /* c3 */
    vmulsd p0_1(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 104(%rsp)           /* w3_l */

    /* normalize */
    vmovsd 88(%rsp), %xmm5
    vaddsd 96(%rsp), %xmm5, %xmm5
    vaddsd 104(%rsp), %xmm5, %xmm5    /* sum in xmm5 */
    vmovsd %xmm5, 88(%rsp)            /* save sum */
    
    vmovsd 64(%rsp), %xmm5            /* c1 */
    vmulsd p0_3(%rip), %xmm5, %xmm5
    vdivsd 88(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, 88(%rsp)            /* w1_l norm */
    
    vmovsd 72(%rsp), %xmm5            /* c2 */
    vmulsd p0_6(%rip), %xmm5, %xmm5
    vdivsd 88(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, 96(%rsp)            /* w2_l norm */
    
    vmovsd 80(%rsp), %xmm5            /* c3 */
    vmulsd p0_1(%rip), %xmm5, %xmm5
    vdivsd 88(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, 104(%rsp)           /* w3_l norm */
.endm

.macro COMPUTE_LEFT_CANDIDATES
    /* cl1 = (-s0 + 5*s1 + 2*s2)/6 */
    vxorpd %xmm5, %xmm5, %xmm5
    vsubsd %xmm0, %xmm5, %xmm5        /* -s0 */
    vmulsd five(%rip), %xmm1, %xmm6   /* 5*s1 */
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm2, %xmm2, %xmm6        /* 2*s2 */
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd c1_6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 112(%rsp)           /* cl1 */

    /* cl2 = (2*s1 + 5*s2 - s3)/6 */
    vaddsd %xmm1, %xmm1, %xmm5        /* 2*s1 */
    vmulsd five(%rip), %xmm2, %xmm6   /* 5*s2 */
    vaddsd %xmm6, %xmm5, %xmm5
    vsubsd %xmm3, %xmm5, %xmm5
    vmulsd c1_6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 120(%rsp)           /* cl2 */

    /* cl3 = (11*s2 - 7*s3 + 2*s4)/6 */
    vmulsd eleven(%rip), %xmm2, %xmm5 /* 11*s2 */
    vmulsd seven(%rip), %xmm3, %xmm6  /* 7*s3 */
    vsubsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm4, %xmm4, %xmm6        /* 2*s4 */
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd c1_6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, 128(%rsp)           /* cl3 */
.endm

.macro COMPUTE_LEFT_VAL
    /* left = w1*cl1 + w2*cl2 + w3*cl3 */
    vmovsd 88(%rsp), %xmm5            /* w1_l */
    vmulsd 112(%rsp), %xmm5, %xmm5
    vmovsd 96(%rsp), %xmm6            /* w2_l */
    vmulsd 120(%rsp), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd 104(%rsp), %xmm6           /* w3_l */
    vmulsd 128(%rsp), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 104(%rsp)           /* left_val (store at 104) */
.endm

.macro MIX_FLAT
    /* face = flat*face + (1-flat)*s2 */
    vmovsd 16(%rsp), %xmm5            /* flat */
    vsubsd %xmm5, one(%rip), %xmm6    /* 1-flat */
    vmovsd 24(%rsp), %xmm7            /* s2 */
    vmulsd %xmm6, %xmm7, %xmm6        /* (1-flat)*s2 */

    /* left */
    vmovsd 104(%rsp), %xmm5           /* left */
    vmulsd 16(%rsp), %xmm5, %xmm5     /* flat*left */
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 104(%rsp)           /* left mixed */

    /* right */
    vmovsd 96(%rsp), %xmm5            /* right */
    vmulsd 16(%rsp), %xmm5, %xmm5     /* flat*right */
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 96(%rsp)            /* right mixed */
.endm

.macro MONOTONICITY_FIX
    /* if (right-s2)*(s2-left) <= 0 -> both = s2 */
    vmovsd 96(%rsp), %xmm5            /* right */
    vmovsd 24(%rsp), %xmm6            /* s2 */
    vsubsd %xmm6, %xmm5, %xmm5        /* right - s2 */
    
    vmovsd 104(%rsp), %xmm7           /* left */
    vsubsd %xmm7, %xmm6, %xmm6        /* s2 - left */
    
    vmulsd %xmm6, %xmm5, %xmm5        /* product */
    vxorpd %xmm6, %xmm6, %xmm6        /* zero */
    vucomisd %xmm6, %xmm5
    jbe .mono_fix_%1
    jmp .mono_done_%1
.mono_fix_%1:
    vmovsd 24(%rsp), %xmm5            /* s2 */
    vmovsd %xmm5, 96(%rsp)            /* right = s2 */
    vmovsd %xmm5, 104(%rsp)           /* left = s2 */
.mono_done_%1:
.endm

.macro STORE_FACES voff
    vmovsd 104(%rsp), %xmm5           /* left */
    vmovsd %xmm5, \voff(%r11)         /* qm */
    vmovsd 96(%rsp), %xmm5            /* right */
    vmovsd %xmm5, \voff(%r9)          /* qp */
.endm

.macro COMPUTE_VAR voff idx
    LOAD_S0_S4 \voff
    COMPUTE_B1
    COMPUTE_B2
    COMPUTE_B3
    COMPUTE_TAU_C
    COMPUTE_RIGHT_WEIGHTS
    COMPUTE_RIGHT_CANDIDATES
    COMPUTE_RIGHT_VAL
    COMPUTE_LEFT_WEIGHTS
    COMPUTE_LEFT_CANDIDATES
    COMPUTE_LEFT_VAL
    MIX_FLAT
    MONOTONICITY_FIX \idx
    STORE_FACES \voff
.endm

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $160, %rsp

    /* Arguments:
     *   RDI = n
     *   RSI = q
     *   RDX = flat
     *   XMM0 = smalldens
     *   XMM1 = smallpres
     *   RCX = qm
     *   R8  = qp
     */
    mov %rdi, %rbx            /* n in rbx (loop counter) */
    mov %rsi, %r12            /* q base */
    mov %rdx, %r13            /* flat base */
    mov %rcx, %r14            /* qm base */
    mov %r8, %r15             /* qp base */

    vmovsd %xmm0, 0(%rsp)     /* smalldens */
    vmovsd %xmm1, 8(%rsp)     /* smallpres */

    xor %rax, %rax            /* i = 0 */

.loop_cell:
    cmp %rbx, %rax
    jge .end_loop

    /* cell_base = q + i*56 (7*8) */
    imul $56, %rax, %r10
    add %r12, %r10

    /* qm_ptr = qm + i*56 */
    imul $56, %rax, %r11
    add %r14, %r11

    /* qp_ptr = qp + i*56 */
    imul $56, %rax, %r9
    add %r15, %r9

    /* Load flat[i] */
    vmovsd (%r13, %rax, 8), %xmm0
    vmovsd %xmm0, 16(%rsp)

    /* Compute all 7 variables */
    COMPUTE_VAR 0, 0      /* density */
    COMPUTE_VAR 8, 1      /* x-velocity */
    COMPUTE_VAR 16, 2     /* y-velocity */
    COMPUTE_VAR 24, 3     /* z-velocity */
    COMPUTE_VAR 32, 4     /* pressure */
    COMPUTE_VAR 40, 5     /* gamma */
    COMPUTE_VAR 48, 6     /* internal energy */

    /* Clamp density (offset 0) and pressure (offset 32) */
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

    inc %rax
    jmp .loop_cell

.end_loop:
    add $160, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_weno, .-spark_weno
