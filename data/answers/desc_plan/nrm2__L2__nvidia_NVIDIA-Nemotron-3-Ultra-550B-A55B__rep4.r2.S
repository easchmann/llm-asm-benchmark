/* double nrm2(long n, const double *x)
 *
 * Computes the Euclidean norm ||x||_2 = sqrt(sum_{i=0}^{n-1} x[i]^2)
 * using AVX2 for the main loop and SSE2 for the remainder/reduction.
 * System V AMD64 ABI: n in RDI, x in RSI, result in XMM0.
 */

.section .text
.align 16
.globl nrm2
.type nrm2, @function
nrm2:
    /* ------------------------------------------------------------
     * Vector loop: process 4 doubles per iteration (256‑bit YMM).
     * ------------------------------------------------------------ */
    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4 (number of 4‑element chunks)
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = vector accumulator (4 doubles)

.Lvector_loop:
    test    %rcx, %rcx
    jz      .Lvector_done
    vmovupd (%rsi), %ymm1         # unaligned load 4 doubles from x
    vmulpd  %ymm1, %ymm1, %ymm1   # square each element
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $32, %rsi             # advance pointer by 4 * 8 = 32 bytes
    dec     %rcx
    jnz     .Lvector_loop

.Lvector_done:
    /* ------------------------------------------------------------
     * Remainder loop: handle the last 0..3 elements with scalar SSE2.
     * ------------------------------------------------------------ */
    mov     %rdi, %rdx            # rdx = n
    and     $3, %rdx              # rdx = n % 4
    vxorpd  %xmm1, %xmm1, %xmm1   # xmm1 = scalar accumulator

.Lrem_loop:
    test    %rdx, %rdx
    jz      .Lrem_done
    movsd   (%rsi), %xmm2         # load one double
    mulsd   %xmm2, %xmm2          # square
    addsd   %xmm2, %xmm1          # accumulate
    add     $8, %rsi              # advance pointer by 8 bytes
    dec     %rdx
    jnz     .Lrem_loop

.Lrem_done:
    /* Add scalar remainder to the first lane of the vector accumulator. */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* ------------------------------------------------------------
     * Horizontal reduction of the 4 partial sums in ymm0.
     * ymm0 = [s0+rem, s1, s2, s3]  (low to high)
     * ------------------------------------------------------------ */
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits (s2, s3)
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [s0+rem+s2, s1+s3]
    vpermilpd $0x1, %xmm0, %xmm1      # xmm1 = [s1+s3, s0+rem+s2] (swap)
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0[0] = total sum
    vsqrtsd %xmm0, %xmm0, %xmm0       # sqrt(sum) -> xmm0 (return value)

    vzeroupper                        # clean upper YMM state for caller
    ret
.size nrm2, .-nrm2
