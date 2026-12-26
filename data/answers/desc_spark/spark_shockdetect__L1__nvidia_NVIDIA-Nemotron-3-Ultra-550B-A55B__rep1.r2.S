/* spark_shockdetect implementation for x86-64 (AVX2) */
.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    /* Arguments (System V AMD64 ABI):
     *   %rdi = n (long)
     *   %rsi = q (const double*)
     *   %xmm0 = tiny (double)
     *   %rcx = shock (long*)
     */

    /* Load constants into XMM registers */
    vmovsd  const_0_5(%rip), %xmm12        // 0.5
    vmovsd  const_0_1(%rip), %xmm13        // 0.1
    vmovq   const_abs_mask(%rip), %xmm14   // 0x7fffffffffffffff (abs mask)
    vmovq   const_sign_mask(%rip), %xmm15  // 0x8000000000000000 (sign mask)
    /* tiny is already in %xmm0 */

    /* Initialize sliding window for cells -1, 0, 1 */
    /* Cell -1 (offset 0) */
    vmovsd  (%rsi), %xmm10                 // rho
    vmaxsd  %xmm0, %xmm10, %xmm10          // max(rho, tiny)
    vmovsd  32(%rsi), %xmm4                // p_im1
    vmovsd  40(%rsi), %xmm11               // gamma
    vmulsd  %xmm4, %xmm11, %xmm11          // gamma * p
    vdivsd  %xmm10, %xmm11, %xmm11         // (gamma*p)/max
    vsqrtsd %xmm11, %xmm11, %xmm1          // c_im1
    vmovsd  8(%rsi), %xmm7                 // u_im1

    /* Cell 0 (offset 56) */
    vmovsd  56(%rsi), %xmm10
    vmaxsd  %xmm0, %xmm10, %xmm10
    vmovsd  88(%rsi), %xmm5                // p_i (56+32)
    vmovsd  96(%rsi), %xmm11               // gamma (56+40)
    vmulsd  %xmm5, %xmm11, %xmm11
    vdivsd  %xmm10, %xmm11, %xmm11
    vsqrtsd %xmm11, %xmm11, %xmm2          // c_i
    vmovsd  64(%rsi), %xmm8                // u_i (56+8)

    /* Cell 1 (offset 112) */
    vmovsd  112(%rsi), %xmm10
    vmaxsd  %xmm0, %xmm10, %xmm10
    vmovsd  144(%rsi), %xmm6               // p_ip1 (112+32)
    vmovsd  152(%rsi), %xmm11              // gamma (112+40)
    vmulsd  %xmm6, %xmm11, %xmm11
    vdivsd  %xmm10, %xmm11, %xmm11
    vsqrtsd %xmm11, %xmm11, %xmm3          // c_ip1
    vmovsd  120(%rsi), %xmm9               // u_ip1 (112+8)

    /* Loop setup */
    mov     %rdi, %r11            // loop counter = n
    mov     %rcx, %r9             // shock pointer
    lea     168(%rsi), %r10       // pointer to cell 2 (next to load)

.loop:
    /* pmin = min(p_im1, p_i, p_ip1) */
    vmovapd %xmm4, %xmm10
    vminsd  %xmm5, %xmm10, %xmm10
    vminsd  %xmm6, %xmm10, %xmm10
    vmulsd  %xmm12, %xmm10, %xmm10           // %xmm10 = 0.5 * pmin

    /* cmin = min(c_im1, c_i, c_ip1) */
    vmovapd %xmm1, %xmm11
    vminsd  %xmm2, %xmm11, %xmm11
    vminsd  %xmm3, %xmm11, %xmm11            // %xmm11 = cmin

    /* div = 0.5 * (u_ip1 - u_im1) */
    vmovapd %xmm9, %xmm15
    vsubsd  %xmm7, %xmm15, %xmm15
    vmulsd  %xmm12, %xmm15, %xmm15           // %xmm15 = div

    /* Condition 2: -(0.1 * cmin) >= div */
    vmulsd  %xmm13, %xmm11, %xmm11           // 0.1 * cmin
    vxorpd  %xmm15, %xmm11, %xmm11           // negate (using sign mask in xmm15? wait xmm15 holds div)
    /* xmm15 holds div, need sign mask. Reload sign mask or use different reg. */
    /* Let's use xmm0 for sign mask temporarily? No, xmm0 is tiny. Use stack or another reg. */
    /* Better: keep sign mask in a register not used. xmm14 is abs mask. xmm15 is div. */
    /* I'll load sign mask into xmm0? No, tiny needed later? No, tiny only used in init. */
    /* But tiny is in xmm0. I can overwrite xmm0. Or use a general purpose register to load constant. */
    /* Simpler: vxorpd const_sign_mask(%rip), %xmm11, %xmm11 */
    vxorpd  const_sign_mask(%rip), %xmm11, %xmm11  // negate
    vcomisd %xmm15, %xmm11
    setae   %dl                            // %dl = condition2

    /* grad = |0.5 * (p_ip1 - p_im1)| */
    vmovapd %xmm6, %xmm11
    vsubsd  %xmm4, %xmm11, %xmm11
    vmulsd  %xmm12, %xmm11, %xmm11
    vandpd  %xmm14, %xmm11, %xmm11           // absolute value

    /* Condition 1: grad >= 0.5 * pmin */
    vcomisd %xmm10, %xmm11
    setae   %al                            // %al = condition1

    /* Combine conditions and store result */
    andb    %dl, %al
    movzbq  %al, %rax
    movq    %rax, (%r9)

    /* Loop control */
    dec     %r11
    jz      .done

    /* Shift window: (im1 <- i, i <- ip1) */
    vmovapd %xmm2, %xmm1   // c_im1 = c_i
    vmovapd %xmm3, %xmm2   // c_i   = c_ip1
    vmovapd %xmm5, %xmm4   // p_im1 = p_i
    vmovapd %xmm6, %xmm5   // p_i   = p_ip1
    vmovapd %xmm8, %xmm7   // u_im1 = u_i
    vmovapd %xmm9, %xmm8   // u_i   = u_ip1

    /* Load next cell (i+2) at %r10 */
    vmovsd  (%r10), %xmm10             // rho
    vmaxsd  %xmm0, %xmm10, %xmm10
    vmovsd  32(%r10), %xmm6            // p_new -> p_ip1
    vmovsd  40(%r10), %xmm11           // gamma
    vmulsd  %xmm6, %xmm11, %xmm11
    vdivsd  %xmm10, %xmm11, %xmm11
    vsqrtsd %xmm11, %xmm11, %xmm3      // c_new -> c_ip1
    vmovsd  8(%r10), %xmm9             // u_new -> u_ip1

    /* Advance pointers */
    add     $56, %r10                  // next cell (56 bytes = 7 doubles)
    add     $8, %r9                    // next shock element (8 bytes = long)

    jmp     .loop

.done:
    ret

.size spark_shockdetect, . - spark_shockdetect

.section .rodata
.align 16
const_0_5:        .double 0.5
const_0_1:        .double 0.1
const_abs_mask:   .quad 0x7fffffffffffffff
const_sign_mask:  .quad 0x8000000000000000

