/*
 * spark_flattening implementation for x86-64 (AVX2)
 * Computes flattening factor for each cell based on pressure and velocity differences.
 */
.section .rodata
.align 16
const_abs_mask:   .quad 0x7FFFFFFFFFFFFFFF   // sign-bit mask for fabs
const_1e_99:      .double 1e-99
const_0_85:       .double 0.85
const_0_1:        .double 0.1
const_0_75:       .double 0.75
const_0_5:        .double 0.5
const_1_0:        .double 1.0
const_0_0:        .double 0.0

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    // Arguments:
    //   rdi = n (long)
    //   rsi = q (const double*)
    //   rdx = flat (double*)
    
    // Load constants into XMM registers (callee-saved XMMs not needed)
    movsd   xmm8,  [const_0_0]        // 0.0
    movsd   xmm9,  [const_abs_mask]   // abs mask
    movsd   xmm10, [const_1e_99]      // 1e-99
    movsd   xmm11, [const_0_85]       // 0.85
    movsd   xmm12, [const_0_1]        // 0.1
    movsd   xmm13, [const_0_75]       // 0.75
    movsd   xmm14, [const_0_5]        // 0.5
    movsd   xmm15, [const_1_0]        // 1.0

    // Initialize loop
    mov     rcx, rdi                  // n -> counter
    test    rcx, rcx
    jz      .Ldone

    lea     r8, [rsi + 21]            // base = q + 7*0 + 21 (cell 0 density)
    mov     r9, rdx                   // flat pointer

.Louter_loop:
    // m = 1.0
    movapd  xmm0, xmm15

    // ---- offset = -1 (ii = i-1) ----
    lea     r10, [r8 - 7]             // cell_ptr for ii = i-1
    call    .Lcompute_f               // updates xmm0 = min(xmm0, f)

    // ---- offset = 0 (ii = i) ----
    mov     r10, r8                   // cell_ptr for ii = i
    call    .Lcompute_f

    // ---- offset = +1 (ii = i+1) ----
    lea     r10, [r8 + 7]             // cell_ptr for ii = i+1
    call    .Lcompute_f

    // Store result
    movsd   [r9], xmm0

    // Next iteration
    add     r8, 7                     // base += 7 (next cell)
    add     r9, 8                     // flat += 8
    dec     rcx
    jnz     .Louter_loop

.Ldone:
    ret

// ============================================================
// Inlined subroutine: compute f for given cell_ptr in r10,
// update m in xmm0 (m = min(m, f))
// Clobbers: xmm1-xmm7, r10, flags
// ============================================================
.Lcompute_f:
    // dp = PRES(ii+1) - PRES(ii-1)
    movsd   xmm1, [r10 + 11]          // PRES(ii+1)
    movsd   xmm2, [r10 - 3]           // PRES(ii-1)
    subsd   xmm1, xmm2                // dp

    // dp2 = PRES(ii+2) - PRES(ii-2)
    movsd   xmm2, [r10 + 18]          // PRES(ii+2)
    movsd   xmm3, [r10 - 10]          // PRES(ii-2)
    subsd   xmm2, xmm3                // dp2

    // ad = |dp|, ad2 = |dp2|
    movapd  xmm3, xmm1
    andpd   xmm3, xmm9                // ad
    movapd  xmm4, xmm2
    andpd   xmm4, xmm9                // ad2

    // beta = ad / max(ad2, 1e-99)
    maxsd   xmm4, xmm10               // max(ad2, 1e-99)
    divsd   xmm3, xmm4                // xmm3 = beta

    // z = ad / (GAMC(ii) * PRES(ii))
    movsd   xmm5, [r10 + 5]           // GAMC(ii)
    movsd   xmm6, [r10 + 4]           // PRES(ii)
    mulsd   xmm5, xmm6                // GAMC * PRES
    movapd  xmm7, xmm3                // save beta? no, we need ad for z. ad is in xmm3? Wait xmm3 now beta.
    // We lost ad (was in xmm3). Need ad again.
    // Recompute ad from xmm1? xmm1 still holds dp. We can do fabs again.
    // Better: keep ad in another register. Let's adjust: after andpd xmm3, copy to xmm7.
    // But we already overwrote xmm3. Let's restructure slightly:
    // We'll recompute ad from xmm1 (dp) since it's cheap.
    movapd  xmm7, xmm1
    andpd   xmm7, xmm9                // ad again
    divsd   xmm7, xmm5                // xmm7 = z

    // f = (0.85 - beta) / 0.1
    movapd  xmm5, xmm11               // 0.85
    subsd   xmm5, xmm3                // 0.85 - beta
    divsd   xmm5, xmm12               // /0.1 -> f

    // clamp f to [0, 1]
    maxsd   xmm5, xmm8                // max(f, 0)
    minsd   xmm5, xmm15               // min(f, 1)

    // if (VELX(ii+1) < VELX(ii-1)) ...
    movsd   xmm6, [r10 + 8]           // VELX(ii+1)
    movsd   xmm4, [r10 - 6]           // VELX(ii-1)
    ucomisd xmm6, xmm4
    jae     .Lvelx_not_less           // if not less (>=), jump

    // fz = (0.75 - z) / 0.5
    movapd  xmm6, xmm13               // 0.75
    subsd   xmm6, xmm7                // 0.75 - z
    divsd   xmm6, xmm14               // /0.5 -> fz
    maxsd   xmm6, xmm8                // max(fz, 0)
    minsd   xmm6, xmm15               // min(fz, 1)
    maxsd   xmm5, xmm6                // f = max(f, fz)
    jmp     .Lf_done

.Lvelx_not_less:
    movapd  xmm5, xmm15               // f = 1.0

.Lf_done:
    // m = min(m, f)
    minsd   xmm0, xmm5
    ret

.size spark_flattening, .-spark_flattening
