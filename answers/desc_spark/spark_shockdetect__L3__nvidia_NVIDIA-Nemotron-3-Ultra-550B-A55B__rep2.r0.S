/* 
 * spark_shockdetect - Shock detection for hydrodynamics
 * 
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * 
 * q holds primitive state for n+2 cells (-1 to n), 7 doubles per cell:
 *   0: density, 1: x-velocity, 2: y-velocity, 3: z-velocity,
 *   4: pressure, 5: adiabatic index (gamma), 6: internal energy per unit volume
 * shock[i] = 1 if cell i (0 <= i < n) is in a shock, else 0.
 * 
 * Conditions for shock:
 * 1) |p_{i+1} - p_{i-1}| >= min(p_{i-1}, p_i, p_{i+1})
 * 2) u_{i+1} - u_{i-1} <= -0.2 * min(c_{i-1}, c_i, c_{i+1})
 *    where c = sqrt(gamma * p / max(density, tiny))
 */

.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF      // mask to clear sign bit (absolute value)
const_minus_0_2:
    .double -0.2                  // -0.2 constant

.section .text
.align 16
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    /* 
     * System V AMD64 calling convention:
     *   rdi = n (long)
     *   rsi = q (const double *)
     *   xmm0 = tiny (double)
     *   rdx = shock (long *)
     */
    mov     r8, rsi                // r8 = pointer to cell i-1 (starts at q, cell -1)
    lea     r9, [rsi + 56]         // r9 = pointer to cell i   (starts at q+56, cell 0)
    lea     r10, [rsi + 112]       // r10 = pointer to cell i+1 (starts at q+112, cell 1)
    xor     rcx, rcx               // rcx = loop index i = 0
    movapd  xmm7, xmm0             // xmm7 = tiny (preserve across loop)
    movsd   xmm8, [rel const_minus_0_2]  // xmm8 = -0.2
    movapd  xmm9, [rel abs_mask]   // xmm9 = absolute value mask

.Loop:
    cmp     rcx, rdi
    jge     .Done

    /* Load pressures: p_im1, p_i, p_ip1 */
    movsd   xmm1, [r8 + 32]        // p_{i-1} (offset 4*8 = 32)
    movsd   xmm2, [r9 + 32]        // p_i
    movsd   xmm3, [r10 + 32]       // p_{i+1}

    /* abs_diff = |p_{i+1} - p_{i-1}| */
    movsd   xmm4, xmm3
    subsd   xmm4, xmm1
    andpd   xmm4, xmm9             // absolute value

    /* min_p = min(p_{i-1}, p_i, p_{i+1}) */
    movsd   xmm5, xmm1
    minsd   xmm5, xmm2
    minsd   xmm5, xmm3

    /* Condition 1: abs_diff >= min_p */
    ucomisd xmm4, xmm5
    setae   al                     // al = 1 if abs_diff >= min_p

    /* Load x-velocities: u_{i-1}, u_{i+1} */
    movsd   xmm10, [r8 + 8]        // u_{i-1} (offset 1*8 = 8)
    movsd   xmm11, [r10 + 8]       // u_{i+1}
    /* u_diff = u_{i+1} - u_{i-1} */
    movsd   xmm12, xmm11
    subsd   xmm12, xmm10           // xmm12 = u_diff

    /* Compute sound speeds c = sqrt(gamma * p / max(density, tiny)) for three cells */
    /* Cell i-1 */
    movsd   xmm13, [r8 + 0]        // density_{i-1}
    maxsd   xmm13, xmm7            // max(density, tiny)
    movsd   xmm14, [r8 + 40]       // gamma_{i-1} (offset 5*8 = 40)
    mulsd   xmm14, xmm1            // gamma * p_{i-1}
    divsd   xmm14, xmm13
    sqrtsd  xmm14, xmm14           // xmm14 = c_{i-1}

    /* Cell i */
    movsd   xmm13, [r9 + 0]        // density_i
    maxsd   xmm13, xmm7
    movsd   xmm15, [r9 + 40]       // gamma_i
    mulsd   xmm15, xmm2            // gamma * p_i
    divsd   xmm15, xmm13
    sqrtsd  xmm15, xmm15           // xmm15 = c_i

    /* Cell i+1 */
    movsd   xmm13, [r10 + 0]       // density_{i+1}
    maxsd   xmm13, xmm7
    movsd   xmm0, [r10 + 40]       // gamma_{i+1} (xmm0 is free now)
    mulsd   xmm0, xmm3             // gamma * p_{i+1}
    divsd   xmm0, xmm13
    sqrtsd  xmm0, xmm0             // xmm0 = c_{i+1}

    /* min_c = min(c_{i-1}, c_i, c_{i+1}) */
    movsd   xmm13, xmm14
    minsd   xmm13, xmm15
    minsd   xmm13, xmm0            // xmm13 = min_c

    /* threshold = -0.2 * min_c */
    mulsd   xmm13, xmm8            // xmm13 = -0.2 * min_c

    /* Condition 2: u_diff <= threshold */
    ucomisd xmm12, xmm13
    setbe   bl                     // bl = 1 if u_diff <= threshold

    /* Combine conditions */
    and     al, bl                 // al = 1 if both conditions true
    movzx   rax, al                // zero-extend to 64-bit (0 or 1)
    mov     [rdx + rcx*8], rax     // shock[i] = rax

    /* Advance to next cell */
    add     r8, 56                 // each cell = 7 doubles = 56 bytes
    add     r9, 56
    add     r10, 56
    inc     rcx
    jmp     .Loop

.Done:
    ret
.size spark_shockdetect, .-spark_shockdetect
