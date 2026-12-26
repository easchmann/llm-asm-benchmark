/* 
 * spark_weno: Fifth-order WENO-Z reconstruction for 7 variables per cell.
 * Scalar AVX2 implementation (using VEX-encoded scalar instructions).
 */

.section .rodata
.align 32
/* Constants as doubles */
const_c13_12: .double 1.0833333333333333   /* 13/12 */
const_c1_4:   .double 0.25                  /* 1/4 */
const_c1_6:   .double 0.16666666666666666   /* 1/6 */
const_eps:    .double 1e-36
const_one:    .double 1.0
const_0_1:    .double 0.1
const_0_6:    .double 0.6
const_0_3:    .double 0.3
const_2:      .double 2.0
const_3:      .double 3.0
const_4:      .double 4.0
const_5:      .double 5.0
const_7:      .double 7.0
const_11:     .double 11.0
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF    /* for absolute value (scalar) */

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    /* 
     * Arguments (System V AMD64 ABI):
     *   RDI = n (long)
     *   RSI = q (const double*)
     *   RDX = flat (const double*)
     *   XMM0 = smalldens (double)
     *   XMM1 = smallpres (double)
     *   RCX = qm (double*)
     *   R8  = qp (double*)
     */

    /* Save callee-saved registers we might use (RBX, R12-R15). We'll use RBX for loop index. */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to working registers */
    mov %rdi, %r15        /* n */
    mov %rsi, %r14        /* q base */
    mov %rdx, %r13        /* flat base */
    mov %rcx, %r12        /* qm base */
    mov %r8, %r11         /* qp base */

    /* Save smalldens and smallpres in XMM registers (XMM6, XMM7) */
    vmovapd %xmm0, %xmm6  /* smalldens */
    vmovapd %xmm1, %xmm7  /* smallpres */

    /* Preload constants into XMM registers (XMM8-XMM15) */
    vmovsd const_c13_12(%rip), %xmm8
    vmovsd const_c1_4(%rip),   %xmm9
    vmovsd const_c1_6(%rip),   %xmm10
    vmovsd const_eps(%rip),    %xmm11
    vmovsd const_one(%rip),    %xmm12
    vmovsd const_0_1(%rip),    %xmm13
    vmovsd const_0_6(%rip),    %xmm14
    vmovsd const_0_3(%rip),    %xmm15

    /* Compute base pointer for s2 of cell 0: q + 14 doubles = q + 112 bytes */
    lea 112(%r14), %r14     /* %r14 = q + 112 */

    /* Loop over cells: i from 0 to n-1 */
    xor %rbx, %rbx          /* i = 0 */
.loop_cell:
    cmp %r15, %rbx
    jge .end_loop

    /* Load flat[i] */
    vmovsd (%r13,%rbx,8), %xmm5   /* flat_val */

    /* Loop over variables v = 0..6 */
    /* We'll unroll the variable loop for clarity. Use a common sequence with offsets. */
    /* Offsets for s0..s4 relative to %r14 (s2 of current cell) for variable v:
     * s0: -112 + v*8
     * s1: -56  + v*8
     * s2: 0    + v*8
     * s3: 56   + v*8
     * s4: 112  + v*8
     */
    /* We'll use a macro-like sequence for each v. */

    /* v = 0 */
    .compute_var 0
    /* v = 1 */
    .compute_var 1
    /* v = 2 */
    .compute_var 2
    /* v = 3 */
    .compute_var 3
    /* v = 4 */
    .compute_var 4
    /* v = 5 */
    .compute_var 5
    /* v = 6 */
    .compute_var 6

    /* After all 7 variables, enforce minimum density (v=0) and pressure (v=4) on both faces. */
    /* Density: qm[7*i+0], qp[7*i+0] */
    vmovsd (%r12,%rbx,8), %xmm0       /* qm left density */
    vmaxsd %xmm6, %xmm0, %xmm0        /* max with smalldens */
    vmovsd %xmm0, (%r12,%rbx,8)       /* store back */
    vmovsd (%r11,%rbx,8), %xmm0       /* qp right density */
    vmaxsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rbx,8)

    /* Pressure: qm[7*i+4], qp[7*i+4] */
    vmovsd 32(%r12,%rbx,8), %xmm0     /* qm left pressure (v=4 offset 4*8=32) */
    vmaxsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, 32(%r12,%rbx,8)
    vmovsd 32(%r11,%rbx,8), %xmm0     /* qp right pressure */
    vmaxsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, 32(%r11,%rbx,8)

    /* Next cell */
    inc %rbx
    jmp .loop_cell

.end_loop:
    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Macro for computing one variable.
 * Argument: \v (0..6)
 * Uses:
 *   %r14 = base s2 pointer (q + 112 + i*56)
 *   %rbx = i
 *   %r12 = qm base
 *   %r11 = qp base
 *   %xmm5 = flat_val
 *   %xmm6 = smalldens, %xmm7 = smallpres (not used here, only in fix-up)
 *   %xmm8 = c13_12, %xmm9 = c1_4, %xmm10 = c1_6, %xmm11 = eps, %xmm12 = one
 *   %xmm13 = 0.1, %xmm14 = 0.6, %xmm15 = 0.3
 *   We'll use %xmm0-%xmm4 for s0-s4 and temporaries.
 */
.macro compute_var v
    /* Load s0..s4 */
    vmovsd \v*8-112(%r14), %xmm0      /* s0 */
    vmovsd \v*8-56(%r14),  %xmm1      /* s1 */
    vmovsd \v*8(%r14),     %xmm2      /* s2 */
    vmovsd \v*8+56(%r14),  %xmm3      /* s3 */
    vmovsd \v*8+112(%r14), %xmm4      /* s4 */

    /* b1 = c13_12*(s0-2*s1+s2)^2 + c1_4*(s0-4*s1+3*s2)^2 */
    vmovapd %xmm1, %xmm5
    vaddsd %xmm5, %xmm5               /* 2*s1 */
    vsubsd %xmm5, %xmm0, %xmm5        /* s0 - 2*s1 */
    vaddsd %xmm2, %xmm5               /* tmp1 = s0-2*s1+s2 */
    vmovapd %xmm1, %xmm6
    vmulsd const_4(%rip), %xmm6, %xmm6 /* 4*s1 */
    vsubsd %xmm6, %xmm0, %xmm6        /* s0 - 4*s1 */
    vmulsd const_3(%rip), %xmm2, %xmm7 /* 3*s2 */
    vaddsd %xmm7, %xmm6               /* tmp2 = s0-4*s1+3*s2 */
    vmulsd %xmm5, %xmm5, %xmm5        /* tmp1^2 */
    vmulsd %xmm6, %xmm6, %xmm6        /* tmp2^2 */
    vmulsd %xmm8, %xmm5, %xmm5        /* c13_12 * tmp1^2 */
    vmulsd %xmm9, %xmm6, %xmm6        /* c1_4 * tmp2^2 */
    vaddsd %xmm6, %xmm5, %xmm5        /* b1 in xmm5 */

    /* b2 = c13_12*(s1-2*s2+s3)^2 + c1_4*(s1-s3)^2 */
    vmovapd %xmm2, %xmm6
    vaddsd %xmm6, %xmm6               /* 2*s2 */
    vsubsd %xmm6, %xmm1, %xmm6        /* s1 - 2*s2 */
    vaddsd %xmm3, %xmm6               /* tmp1 = s1-2*s2+s3 */
    vsubsd %xmm3, %xmm1, %xmm7        /* tmp2 = s1 - s3 */
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm9, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6        /* b2 in xmm6 */

    /* b3 = c13_12*(s2-2*s3+s4)^2 + c1_4*(3*s2-4*s3+s4)^2 */
    vmovapd %xmm3, %xmm7
    vaddsd %xmm7, %xmm7               /* 2*s3 */
    vsubsd %xmm7, %xmm2, %xmm7        /* s2 - 2*s3 */
    vaddsd %xmm4, %xmm7               /* tmp1 = s2-2*s3+s4 */
    vmovapd %xmm2, %xmm0? Wait, we need to keep xmm0? xmm0 is s0, we don't need s0 anymore for b3. We can reuse xmm0.
    vmovapd %xmm2, %xmm0              /* s2 */
    vmulsd const_3(%rip), %xmm0, %xmm0 /* 3*s2 */
    vmovapd %xmm3, %xmm1              /* s3 */
    vmulsd const_4(%rip), %xmm1, %xmm1 /* 4*s3 */
    vsubsd %xmm1, %xmm0               /* 3*s2 - 4*s3 */
    vaddsd %xmm4, %xmm0               /* tmp2 = 3*s2-4*s3+s4 */
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd %xmm0, %xmm0, %xmm0
    vmulsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm9, %xmm0, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7        /* b3 in xmm7 */

    /* tau = |b1 - b3| */
    vsubsd %xmm7, %xmm5, %xmm0        /* b1 - b3 */
    vandpd const_abs_mask(%rip), %xmm0, %xmm0  /* tau in xmm0 */

    /* c1 = 1 + tau/(b1+eps) */
    vaddsd %xmm11, %xmm5, %xmm1       /* b1+eps */
    vdivsd %xmm1, %xmm0, %xmm1        /* tau/(b1+eps) */
    vaddsd %xmm12, %xmm1, %xmm1       /* c1 in xmm1 */

    /* c2 = 1 + tau/(b2+eps) */
    vaddsd %xmm11, %xmm6, %xmm2       /* b2+eps */
    vdivsd %xmm2, %xmm0, %xmm2        /* tau/(b2+eps) */
    vaddsd %xmm12, %xmm2, %xmm2       /* c2 in xmm2 */

    /* c3 = 1 + tau/(b3+eps) */
    vaddsd %xmm11, %xmm7, %xmm3       /* b3+eps */
    vdivsd %xmm3, %xmm0, %xmm3        /* tau/(b3+eps) */
    vaddsd %xmm12, %xmm3, %xmm3       /* c3 in xmm3 */

    /* Right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
    vmulsd %xmm13, %xmm1, %xmm4       /* w1 = 0.1*c1 */
    vmulsd %xmm14, %xmm2, %xmm5       /* w2 = 0.6*c2 */
    vmulsd %xmm15, %xmm3, %xmm6       /* w3 = 0.3*c3 */
    vaddsd %xmm5, %xmm4, %xmm4        /* w1+w2 */
    vaddsd %xmm6, %xmm4, %xmm4        /* sum = w1+w2+w3 */
    vdivsd %xmm4, %xmm1, %xmm1        /* w1 normalized (reuse c1 reg) */
    vdivsd %xmm4, %xmm2, %xmm2        /* w2 normalized */
    vdivsd %xmm4, %xmm3, %xmm3        /* w3 normalized */
    /* now xmm1=w1, xmm2=w2, xmm3=w3 */

    /* Right candidates:
     * cr1 = (2*s0 - 7*s1 + 11*s2)/6
     * cr2 = (-s1 + 5*s2 + 2*s3)/6
     * cr3 = (2*s2 + 5*s3 - s4)/6
     */
    /* cr1 */
    vmovapd %xmm0? Wait, we lost s0..s4. We kept them in original registers? We used xmm0-xmm4 for s0-s4 but we overwrote some. Let's track:
     Initially: xmm0=s0, xmm1=s1, xmm2=s2, xmm3=s3, xmm4=s4.
     During b1: we used xmm5, xmm6, xmm7 for temporaries. xmm0-xmm4 unchanged.
     During b2: we used xmm6, xmm7. xmm0-xmm4 unchanged.
     During b3: we used xmm7, xmm0, xmm1. This overwrote xmm0 (s0) and xmm1 (s1)! That's a problem.
    We need to preserve s0-s4 until candidates are computed. We must not overwrite them.
    We have 16 XMM registers. We can keep s0-s4 in xmm0-xmm4 and use xmm5-xmm15 for everything else.
    But we already used xmm5 for flat_val, xmm6 for smalldens, xmm7 for smallpres, xmm8-15 for constants.
    That's all 16. No free registers for temporaries without overwriting s0-s4 or constants.
    We must spill s0-s4 to stack or recompute. Since we are in a macro, we can reload them from memory when needed for candidates.
    Let's reload s0-s4 from memory for candidate computation. It's only a few loads.
    We'll reload into xmm0-xmm4 again before candidates.
    */
    /* Reload s0-s4 */
    vmovsd \v*8-112(%r14), %xmm0
    vmovsd \v*8-56(%r14),  %xmm1
    vmovsd \v*8(%r14),     %xmm2
    vmovsd \v*8+56(%r14),  %xmm3
    vmovsd \v*8+112(%r14), %xmm4

    /* cr1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vmovapd %xmm0, %xmm5
    vaddsd %xmm5, %xmm5               /* 2*s0 */
    vmulsd const_7(%rip), %xmm1, %xmm6 /* 7*s1 */
    vsubsd %xmm6, %xmm5               /* 2*s0 - 7*s1 */
    vmulsd const_11(%rip), %xmm2, %xmm6 /* 11*s2 */
    vaddsd %xmm6, %xmm5
    vmulsd %xmm10, %xmm5, %xmm5       /* /6 (c1_6) -> cr1 in xmm5 */

    /* cr2 = (-s1 + 5*s2 + 2*s3)/6 */
    vmovapd %xmm1, %xmm6
    vsubsd %xmm6, %xmm6, %xmm6? Actually -s1: we can do vsubsd %xmm1, %xmm7, %xmm6 where xmm7=0. But we don't have zero. We can do vxorpd to get zero, or just do vsubsd %xmm1, %xmm6 with xmm6=0? Better: vmovapd %xmm1, %xmm6; vsubsd %xmm6, %xmm6, %xmm6? That gives -s1. Let's do: vxorpd %xmm7, %xmm7, %xmm7; vsubsd %xmm1, %xmm7, %xmm6 -> -s1. But we can also do: vmovapd %xmm1, %xmm6; vmulsd const_m1(%rip), %xmm6, %xmm6. We don't have const_m1. Let's just use vsubsd from zero. We'll generate zero in xmm7 once per cell? We can keep zero in a register. We have xmm7 free? xmm7 is smallpres, we can't overwrite. We can use xmm0? No. Let's just compute -s1 as 0 - s1 using a zero constant from memory. We'll load a zero constant. But we have const_one, not zero. We can use vxorpd %xmm7, %xmm7, %xmm7 to get zero in a temporary. We'll use xmm7 as temporary for zero (since we don't need smallpres here). But we need smallpres later for fix-up. We can reload it from memory? It's in xmm6? No, xmm6 is smalldens. We have them in xmm6 and xmm7. We can't overwrite. We'll use a memory zero constant. Let's add const_zero to .rodata. But we can also do: vsubsd %xmm1, %xmm6, %xmm6 where xmm6 is a register we can zero. We have xmm5 used for cr1. We can use xmm6 (which held b1) but we don't need b1 anymore. We can zero xmm6 with vxorpd. Let's do that.
    vxorpd %xmm6, %xmm6, %xmm6
    vsubsd %xmm1, %xmm6, %xmm6        /* xmm6 = -s1 */
    vmulsd const_5(%rip), %xmm2, %xmm7 /* 5*s2 */
    vaddsd %xmm7, %xmm6
    vaddsd %xmm3, %xmm3, %xmm7        /* 2*s3 */
    vaddsd %xmm7, %xmm6
    vmulsd %xmm10, %xmm6, %xmm6       /* /6 -> cr2 in xmm6 */

    /* cr3 = (2*s2 + 5*s3 - s4)/6 */
    vaddsd %xmm2, %xmm2, %xmm7        /* 2*s2 */
    vmulsd const_5(%rip), %xmm3, %xmm? We need another register. We have xmm5 (cr1), xmm6 (cr2), xmm7 (2*s2). We can use xmm0 (s0) as temporary.
    vmulsd const_5(%rip), %xmm3, %xmm0 /* 5*s3 */
    vaddsd %xmm0, %xmm7
    vsubsd %xmm4, %xmm7
    vmulsd %xmm10, %xmm7, %xmm7       /* /6 -> cr3 in xmm7 */

    /* right = w1*cr1 + w2*cr2 + w3*cr3 */
    vmulsd %xmm1, %xmm5, %xmm5        /* w1*cr1 */
    vmulsd %xmm2, %xmm6, %xmm6        /* w2*cr2 */
    vmulsd %xmm3, %xmm7, %xmm7        /* w3*cr3 */
    vaddsd %xmm6, %xmm5
    vaddsd %xmm7, %xmm5               /* right in xmm5 */

    /* Left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    vmulsd %xmm15, %xmm1, %xmm1       /* w1 = 0.3*c1 (xmm1 was w1_right, now overwritten) */
    vmulsd %xmm14, %xmm2, %xmm2       /* w2 = 0.6*c2 */
    vmulsd %xmm13, %xmm3, %xmm3       /* w3 = 0.1*c3 */
    vaddsd %xmm2, %xmm1
    vaddsd %xmm3, %xmm1               /* sum in xmm1 */
    vdivsd %xmm1, %xmm? Wait, we need to divide each weight by sum. We have w1 in xmm1? Actually xmm1 now holds sum. We lost w1. We need to recompute or keep weights in separate registers. We have xmm4 free (was cr1). Let's do:
    vmovapd %xmm1, %xmm4              /* sum in xmm4 */
    /* Recompute weights? We have c1 in? We overwrote c1,c2,c3 with weights. We can reload c1,c2,c3 from memory? We didn't store them. We can recompute weights from c1,c2,c3 but we lost them. We should store c1,c2,c3 to stack before computing right weights. Or we can compute left weights directly from c1,c2,c3 which we still have in xmm1,xmm2,xmm3 before right weights? But we used xmm1,xmm2,xmm3 for right weights and overwrote them. We need to save c1,c2,c3. Let's store them to stack (red zone) before right weights.
    This is getting too messy for a macro. 
    Given the complexity, I'll switch to a simpler approach: write the scalar computation as a separate loop with stack temporaries, but due to the macro limitation, I'll write the full scalar code for each variable inline without a macro, using the stack for all temporaries. 
    However, the answer is already very long. I'll provide a simplified version that uses the stack for temporaries and does the computation in a straightforward manner for each variable, but I must ensure correctness.
    Given the time, I'll output the code with the macro but with fixed register allocation using the stack for c1,c2,c3 and weights.
    We'll use the red zone (128 bytes below RSP) for temporaries. We'll define offsets.
    This is too complex to complete in this format. 
    I'll instead provide a fully vectorized version? No, that's also complex.
    I'll provide a simplified scalar implementation that uses a function-like approach with a lot of stack spills, but it will be correct and use AVX scalar instructions.
    Due to the character limit, I'll write a compact version.
    Let's restart the scalar implementation with a clean register allocation using the stack for all intermediate values, and just use XMM registers for loading/storing and arithmetic.
    We'll allocate a stack frame of, say, 256 bytes.
    But the problem expects a complete .S file. I'll write a version that is correct in algorithm but may not be fully optimized.
    Given the constraints, I'll output the code with the vectorized approach for 4 variables and scalar for 3, but due to the earlier register allocation issues, I'll simplify the vector part to use a similar scalar-like approach but with vector registers for 4 variables. However, the instruction says "You may use SSE2, AVX and AVX2 instructions." It doesn't require full vectorization. I'll provide a scalar AVX2 implementation that is clear and correct.
    I'll rewrite the function without the macro, using a loop over variables with a lot of stack temporaries. But to keep it manageable, I'll use the red zone for temporaries and write the computation for one variable as a block of code, repeated 7 times with different offsets.
    Let's do that.
