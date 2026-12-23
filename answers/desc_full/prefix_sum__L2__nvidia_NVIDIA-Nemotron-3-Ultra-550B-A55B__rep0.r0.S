/*
 * Prefix sum (inclusive scan) implementation using AVX2.
 * void prefix_sum(long n, const long *a, long *out)
 * System V AMD64 ABI: n in %rdi, a in %rsi, out in %rdx.
 */
.section .text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    /* Arguments:
     *   %rdi = n (count, >= 1)
     *   %rsi = a (input array)
     *   %rdx = out (output array)
     */

    /* Running sum (carry) in %rax, initialized to 0 */
    xorq    %rax, %rax

    /* Check if we can enter vectorized loop (n >= 4) */
    cmpq    $4, %rdi
    jl      .Lscalar

    /* Vectorized loop: process 4 elements (32 bytes) per iteration */
    .p2align 4
.Lvec_loop:
    /* Load 4 elements from input */
    vmovdqu (%rsi), %ymm0

    /* Horizontal inclusive scan within 4 lanes (AVX2) */
    /* Step 1: Scan within 128-bit lanes (pairs) */
    vmovdqa %ymm0, %ymm1
    vpsrldq $8, %ymm1, %ymm1          # Shift right 1 qword per 128-bit lane
    vaddq   %ymm1, %ymm0, %ymm0       # ymm0 = [a0, a0+a1, a2, a2+a3]

    /* Step 2: Propagate sum of lane 0 (a0+a1) to lane 1 (a2, a2+a3) */
    vperm2i128 $0x00, %ymm0, %ymm0, %ymm1  # Duplicate low 128-bit lane -> [a0, S01, a0, S01]
    vpermq     $0x55, %ymm1, %ymm1         # Broadcast qword 1 (S01) to all 4 lanes
    vaddq      %ymm1, %ymm0, %ymm2         # ymm2 = ymm0 + S01 (adds S01 to all lanes)

    /* Step 3: Blend: keep low lane from ymm0, take high lane from ymm2 */
    /* Immediate 0xC (1100b): lanes 0,1 from src1 (ymm0); lanes 2,3 from src2 (ymm2) */
    vblendpd $0xC, %ymm2, %ymm0, %ymm0     # ymm0 = [a0, S01, a2+S01, S23+S01]

    /* Add running carry (in %rax) to all 4 lanes */
    vpbroadcastq %rax, %ymm1
    vaddq        %ymm1, %ymm0, %ymm0

    /* Store result */
    vmovdqu %ymm0, (%rdx)

    /* Update carry: extract last qword (total sum of this chunk + old carry) */
    vextracti128 $1, %ymm0, %xmm2   # Extract high 128 bits [a2+S01+C, S23+S01+C]
    vpextrq      $1, %xmm2, %rax    # Extract high qword (total sum) -> %rax

    /* Advance pointers and counters */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvec_loop

    /* Scalar remainder loop (n = 0, 1, 2, 3) */
.Lscalar:
    testq   %rdi, %rdi
    jz      .Lend

.Lscalar_loop:
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    /* Clean upper YMM state for SSE/AVX transition */
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
