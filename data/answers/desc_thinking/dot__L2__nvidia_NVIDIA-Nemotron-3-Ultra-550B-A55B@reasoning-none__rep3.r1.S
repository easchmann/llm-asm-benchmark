.section .text
.global dot
.type dot, @function

dot:
    /* Arguments:
     *   %rdi = n (long)
     *   %rsi = x (const double *)
     *   %rdx = y (const double *)
     * Return value in %xmm0
     */

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    /* Use VEX-encoded AVX instructions to avoid partial register penalties
     * and reduce code size. VZEROUPPER not needed since we only use XMM/YMM. */

    vxorpd  %ymm0, %ymm0, %ymm0      # sum0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1      # sum1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2      # sum2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3      # sum3 = 0

    movq    %rdi, %rcx
    shrq    $4, %rcx                 # rcx = n / 4 (number of 4-element vectors)
    je      .Ltail_start

    /* Align pointers to 32 bytes for aligned loads.
     * We'll peel up to 3 iterations to align x. */
    movq    %rsi, %r8
    andq    $31, %r8                 # misalignment of x in bytes
    jz      .Lvector_loop_aligned

    /* x not aligned: peel up to 3 elements to align it */
    negq    %r8
    shrq    $3, %r8                  # bytes -> elements (0..3)
    cmpq    %rcx, %r8
    cmova   %rcx, %r8                # don't peel more than we have vectors
    testq   %r8, %r8
    jz      .Lvector_loop_aligned

.Lpeel_align:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0      # accumulate in sum0 low
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lpeel_align
    subq    %r8, %rcx                # rcx -= peeled (r8 is now 0)
    jz      .Lhorizontal_add

.Lvector_loop_aligned:
    /* Main loop: process 4 doubles per iteration (YMM = 4 x double) */
    .p2align 4
.Lvector_loop:
    vmovapd (%rsi), %ymm4
    vmovapd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovapd 32(%rsi), %ymm4
    vmovapd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovapd 64(%rsi), %ymm4
    vmovapd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovapd 96(%rsi), %ymm4
    vmovapd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    subq    $4, %rcx
    jnz     .Lvector_loop

    /* Combine the four YMM accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

.Lhorizontal_add:
    /* Horizontal sum of ymm0 (4 doubles) -> xmm0 scalar */
    vextractf128 $1, %ymm0, %xmm1    # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # sum pairs
    vpermilpd $1, %xmm0, %xmm1       # swap
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_start:
    /* Handle remaining elements (n % 4) */
    movq    %rdi, %rcx
    andq    $3, %rcx                 # rcx = n % 4
    jz      .Lreturn

.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Lreturn:
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
