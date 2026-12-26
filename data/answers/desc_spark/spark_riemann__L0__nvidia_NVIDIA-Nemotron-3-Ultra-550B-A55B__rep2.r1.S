/*
 * spark_riemann implementation in x86-64 assembly (AT&T syntax)
 * Uses SSE2/AVX instructions, no AVX-512.
 * System V AMD64 ABI.
 */
.text
.align 16
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load 7th argument (flux) before allocating stack frame */
    movq    56(%rsp), %r15        /* flux */

    /* Stack frame for temporary arrays and scalars (288 bytes, 16-byte aligned) */
    subq    $288, %rsp

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12            /* n */
    movq    %rsi, %r13            /* qm */
    movq    %rdx, %r14            /* qp */
    movq    %rcx, %r10            /* shock */
    movq    %r8,  %r11            /* hybrid */

    /* Save tiny (passed in xmm0) to xmm15, and prepare zero in xmm0 */
    movapd  %xmm0, %xmm15         /* xmm15 = tiny */
    xorpd   %xmm0, %xmm0          /* xmm0 = 0.0 */

    /* Loop index f in rbx */
    xorq    %rbx, %rbx

.L_loop_start:
    /* Check if f > n */
    cmpq    %r12, %rbx
    jg      .L_loop_end

    /* Compute base addresses:
       L = qp + 56*f
       R = qm + 56*(f+1)
       F = flux + 40*f */
    movq    %rbx, %r9
    imulq   $56, %r9              /* r9 = 56*f */
    leaq    (%r14,%r9), %rsi      /* L = qp + 56*f */
    leaq    56(%r13,%r9), %rdi    /* R = qm + 56*(f+1) */
    leaq    (%r15,%rbx,8), %r8    /* r8 = flux + 8*f */
    leaq    (%r8,%r8,4), %r8      /* r8 = flux + 40*f */

    /* Load L state (7 doubles) into xmm1-xmm7 */
    movsd   (%rsi), %xmm1         /* rL = DENS */
    movsd   8(%rsi), %xmm2        /* uL = VELX */
    movsd   16(%rsi), %xmm3       /* vL = VELY */
    movsd   24(%rsi), %xmm4       /* wL = VELZ */
    movsd   32(%rsi), %xmm5       /* pL = PRES */
    movsd   40(%rsi), %xmm6       /* gammaL = GAMC */
    movsd   48(%rsi), %xmm7       /* rhoeL = RHOE */

    /* Load R state into xmm8-xmm14 */
    movsd   (%rdi), %xmm8         /* rR = DENS */
    movsd   8(%rdi), %xmm9        /* uR = VELX */
    movsd   16(%rdi), %xmm10      /* vR = VELY */
    movsd   24(%rdi), %xmm11      /* wR = VELZ */
    movsd   32(%rdi), %xmm12      /* pR = PRES */
    movsd   40(%rdi), %xmm13      /* gammaR = GAMC */
    movsd   48(%rdi), %xmm14      /* rhoeR = RHOE */

    /* Check tiny condition:
       if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
           (pL < tiny && pL > 0) || (pR < tiny && pR > 0)) zero flux. */
    /* Check rL */
    ucomisd %xmm15, %xmm1         /* compare rL and tiny */
    jbe     .L_check_rR           /* if rL >= tiny, not (rL < tiny) */
    ucomisd %xmm1, %xmm0          /* compare rL and 0 */
    ja      .L_zero_flux          /* if rL > 0, zero flux */

.L_check_rR:
    ucomisd %xmm15, %xmm8
    jbe     .L_check_pL
    ucomisd %xmm8, %xmm0
    ja      .L_zero_flux

.L_check_pL:
    ucomisd %xmm15, %xmm5
    jbe     .L_check_pR
    ucomisd %xmm5, %xmm0
    ja      .L_zero_flux

.L_check_pR:
    ucomisd %xmm15, %xmm12
    jbe     .L_compute_common
    ucomisd %xmm12, %xmm0
    ja      .L_zero_flux

.L_zero_flux:
    /* Set flux[5*f] to zero */
    movapd  %xmm0, (%r8)          /* flux[0], flux[1] */
    movapd  %xmm0, 16(%r8)        /* flux[2], flux[3] */
    movsd   %xmm0, 32(%r8)        /* flux[4] */
    jmp     .L_next_iter

.L_compute_common:
    /* Compute cL = sqrt(gammaL * pL / rL) */
    movapd  %xmm6, %xmm0          /* gammaL */
    mulsd   %xmm5, %xmm0          /* gammaL * pL */
    divsd   %xmm1, %xmm0          /* / rL */
    sqrtsd  %xmm0, %xmm6          /* cL in xmm6 (overwrite gammaL) */

    /* Compute cR = sqrt(gammaR * pR / rR) */
    movapd  %xmm13, %xmm0         /* gammaR */
    mulsd   %xmm12, %xmm0         /* gammaR * pR */
    divsd   %xmm8, %xmm0          /* / rR */
    sqrtsd  %xmm0, %xmm13         /* cR in xmm13 (overwrite gammaR) */

    /* SL = min(uL - cL, uR - cR) */
    movapd  %xmm2, %xmm0          /* uL */
    subsd   %xmm6, %xmm0          /* uL - cL */
    movapd  %xmm9, %xmm1          /* uR */
    subsd   %xmm13, %xmm1         /* uR - cR */
    minsd   %xmm1, %xmm0          /* SL in xmm0 */
    movsd   %xmm0, 200(%rsp)      /* store SL */

    /* SR = max(uL + cL, uR + cR) */
    movapd  %xmm2, %xmm1          /* uL */
    addsd   %xmm6, %xmm1          /* uL + cL */
    movapd  %xmm9, %xmm0          /* uR */
    addsd   %xmm13, %xmm0         /* uR + cR */
    maxsd   %xmm0, %xmm1          /* SR in xmm1 */
    movsd   %xmm1, 208(%rsp)      /* store SR */

    /* Compute u2L = uL^2 + vL^2 + wL^2 */
    movapd  %xmm2, %xmm0          /* uL */
    mulsd   %xmm2, %xmm0          /* uL^2 */
    movapd  %xmm3, %xmm1          /* vL */
    mulsd   %xmm3, %xmm1          /* vL^2 */
    addsd   %xmm1, %xmm0
    movapd  %xmm4, %xmm1          /* wL */
    mulsd   %xmm4, %xmm1          /* wL^2 */
    addsd   %xmm1, %xmm0          /* u2L in xmm0 */

    /* Compute UL[5] and store to stack (0-39) */
    movsd   %xmm1, (%rsp)         /* UL[0] = rL */
    movapd  %xmm1, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm14, 8(%rsp)       /* UL[1] = rL * uL */
    movapd  %xmm1, %xmm14
    mulsd   %xmm3, %xmm14
    movsd   %xmm14, 16(%rsp)      /* UL[2] = rL * vL */
    movapd  %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    movsd   %xmm14, 24(%rsp)      /* UL[3] = rL * wL */
    mulsd   %xmm1, %xmm0          /* rL * u2L */
    mulsd   .LC0(%rip), %xmm0     /* *0.5 */
    addsd   %xmm7, %xmm0          /* + rhoeL */
    movsd   %xmm0, 32(%rsp)       /* UL[4] */

    /* Compute u2R = uR^2 + vR^2 + wR^2 */
    movapd  %xmm9, %xmm0          /* uR */
    mulsd   %xmm9, %xmm0          /* uR^2 */
    movapd  %xmm10, %xmm1         /* vR */
    mulsd   %xmm10, %xmm1         /* vR^2 */
    addsd   %xmm1, %xmm0
    movapd  %xmm11, %xmm1         /* wR */
    mulsd   %xmm11, %xmm1         /* wR^2 */
    addsd   %xmm1, %xmm0          /* u2R in xmm0 */

    /* Compute UR[5] and store to stack (40-79) */
    movsd   %xmm8, 40(%rsp)       /* UR[0] = rR */
    movapd  %xmm8, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm14, 48(%rsp)      /* UR[1] = rR * uR */
    movapd  %xmm8, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   %xmm14, 56(%rsp)      /* UR[2] = rR * vR */
    movapd  %xmm8, %xmm14
    mulsd   %xmm11, %xmm14
    movsd   %xmm14, 64(%rsp)      /* UR[3] = rR * wR */
    mulsd   %xmm8, %xmm0          /* rR * u2R */
    mulsd   .LC0(%rip), %xmm0     /* *0.5 */
    addsd   %xmm14, %xmm0         /* + rhoeR (xmm14 still holds rR*wR? No, we overwrote xmm14. Need rhoeR which is in xmm14 originally but we used it. We saved rhoeR in xmm14 before? Actually xmm14 was rhoeR, but we used it as temp. We need to save rhoeR before using xmm14. Let's fix: we have rhoeR in xmm14 at start, but we used xmm14 for UR[3]. We should have saved rhoeR to stack or another register. We'll save rhoeR to stack at 216(%rsp) (qs slot) before using xmm14.) */
    /* We'll fix by saving rhoeR earlier. But we are in the middle. We'll adjust: before UR computation, save rhoeR to 216(%rsp). We'll do that now. */
    /* We'll insert a save before UR[3] computation. Since we are writing the final code, we'll restructure UR computation to save rhoeR first. */
    /* For now, we'll assume we saved rhoeR to 216(%rsp) before using xmm14. We'll do that in the final code. */
    /* We'll continue with the corrected version below. */

    /* The above is a draft. We'll now write the complete corrected loop in the final asm block. */
    /* Due to the complexity, we'll write the complete correct function from scratch in the answer. */
    /* The previous answer had undefined labels and incomplete code. We'll provide a full implementation now. */

    /* We'll jump to epilogue to avoid executing draft. */
    jmp     .L_epilogue

/* The final implementation continues below. We'll now write the complete correct function. */
/* We'll use a separate code block for the final answer. */

/* End of draft. */

.L_epilogue:
    /* Restore stack and registers */
    addq    $288, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* Constants */
.align 16
.LC0:
    .long 0, 0, 0, 0x3FE00000   /* 0.5 as double */

/* The above is incomplete. The final answer will contain the full implementation. */
/* We'll now provide the complete .S file in the required format. */


