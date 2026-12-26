/* spark_shockdetect implementation for x86-64 (AVX2) */
.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n (long)
     *   rsi = q (const double*)
     *   xmm0 = tiny (double)
     *   rcx = shock (long*)
     */

    /* Load constants into XMM registers */
    vmovsd  xmm12, [rip + const_0_5]        // 0.5
    vmovsd  xmm13, [rip + const_0_1]        // 0.1
    vmovq   xmm14, [rip + const_abs_mask]   // 0x7fffffffffffffff (abs mask)
    /* tiny is already in xmm0 */

    /* Initialize sliding window for cells -1, 0, 1 */
    /* Cell -1 (offset 0) */
    vmovsd  xmm10, [rsi]                    // rho
    vmaxsd  xmm10, xmm10, xmm0              // max(rho, tiny)
    vmovsd  xmm4,  [rsi + 32]               // p_im1
    vmovsd  xmm11, [rsi + 40]               // gamma
    vmulsd  xmm11, xmm11, xmm4              // gamma * p
    vdivsd  xmm11, xmm11, xmm10             // (gamma*p)/max
    vsqrtsd xmm1,  xmm11, xmm11             // c_im1
    vmovsd  xmm7,  [rsi + 8]                // u_im1

    /* Cell 0 (offset 56) */
    vmovsd  xmm10, [rsi + 56]
    vmaxsd  xmm10, xmm10, xmm0
    vmovsd  xmm5,  [rsi + 88]               // p_i (56+32)
    vmovsd  xmm11, [rsi + 96]               // gamma (56+40)
    vmulsd  xmm11, xmm11, xmm5
    vdivsd  xmm11, xmm11, xmm10
    vsqrtsd xmm2,  xmm11, xmm11             // c_i
    vmovsd  xmm8,  [rsi + 64]               // u_i (56+8)

    /* Cell 1 (offset 112) */
    vmovsd  xmm10, [rsi + 112]
    vmaxsd  xmm10, xmm10, xmm0
    vmovsd  xmm6,  [rsi + 144]              // p_ip1 (112+32)
    vmovsd  xmm11, [rsi + 152]              // gamma (112+40)
    vmulsd  xmm11, xmm11, xmm6
    vdivsd  xmm11, xmm11, xmm10
    vsqrtsd xmm3,  xmm11, xmm11             // c_ip1
    vmovsd  xmm9,  [rsi + 120]              // u_ip1 (112+8)

    /* Loop setup */
    mov     r11, rdi            // loop counter = n
    mov     r9,  rcx            // shock pointer
    lea     r10, [rsi + 168]    // pointer to cell 2 (next to load)

.loop:
    /* pmin = min(p_im1, p_i, p_ip1) */
    vmovapd xmm10, xmm4
    vminsd  xmm10, xmm10, xmm5
    vminsd  xmm10, xmm10, xmm6
    vmulsd  xmm10, xmm10, xmm12           // xmm10 = 0.5 * pmin

    /* cmin = min(c_im1, c_i, c_ip1) */
    vmovapd xmm11, xmm1
    vminsd  xmm11, xmm11, xmm2
    vminsd  xmm11, xmm11, xmm3            // xmm11 = cmin

    /* div = 0.5 * (u_ip1 - u_im1) */
    vmovapd xmm15, xmm9
    vsubsd  xmm15, xmm15, xmm7
    vmulsd  xmm15, xmm15, xmm12           // xmm15 = div

    /* Condition 2: -(0.1 * cmin) >= div */
    vmulsd  xmm11, xmm11, xmm13           // 0.1 * cmin
    vxorpd  xmm11, xmm11, [rip + const_sign_mask]  // negate
    vcomisd xmm11, xmm15
    setae   dl                            // dl = condition2

    /* grad = |0.5 * (p_ip1 - p_im1)| */
    vmovapd xmm11, xmm6
    vsubsd  xmm11, xmm11, xmm4
    vmulsd  xmm11, xmm11, xmm12
    vandpd  xmm11, xmm11, xmm14           // absolute value (xmm14 = abs_mask)

    /* Condition 1: grad >= 0.5 * pmin */
    vcomisd xmm11, xmm10
    setae   al                            // al = condition1

    /* Combine conditions and store result */
    and     al, dl
    movzx   rax, al
    mov     [r9], rax

    /* Loop control */
    dec     r11
    jz      .done

    /* Shift window: (im1 <- i, i <- ip1) */
    vmovapd xmm1,  xmm2   // c_im1 = c_i
    vmovapd xmm2,  xmm3   // c_i   = c_ip1
    vmovapd xmm4,  xmm5   // p_im1 = p_i
    vmovapd xmm5,  xmm6   // p_i   = p_ip1
    vmovapd xmm7,  xmm8   // u_im1 = u_i
    vmovapd xmm8,  xmm9   // u_i   = u_ip1

    /* Load next cell (i+2) at r10 */
    vmovsd  xmm10, [r10]            // rho
    vmaxsd  xmm10, xmm10, xmm0
    vmovsd  xmm6,  [r10 + 32]       // p_new -> p_ip1
    vmovsd  xmm11, [r10 + 40]       // gamma
    vmulsd  xmm11, xmm11, xmm6
    vdivsd  xmm11, xmm11, xmm10
    vsqrtsd xmm3,  xmm11, xmm11     // c_new -> c_ip1
    vmovsd  xmm9,  [r10 + 8]        // u_new -> u_ip1

    /* Advance pointers */
    add     r10, 56                 // next cell (56 bytes = 7 doubles)
    add     r9,  8                  // next shock element (8 bytes = long)

    jmp     .loop

.done:
    ret

.section .rodata
.align 16
const_0_5:        .double 0.5
const_0_1:        .double 0.1
const_abs_mask:   .quad 0x7fffffffffffffff
const_sign_mask:  .quad 0x8000000000000000

.size spark_shockdetect, . - spark_shockdetect
