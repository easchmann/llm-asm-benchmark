#include <immintrin.h>

.globl dot
.type dot, @function
.align 32

dot:
    /* ------------------------------------------------------------
     * System V AMD64 calling convention:
     *   rdi = n (long)
     *   rsi = x (const double *)
     *   rdx = y (const double *)
     *   xmm0 returns the double result
     * ------------------------------------------------------------ */

    testq   %rdi, %rdi                # n == 0 ?
    jle     .Lreturn_zero             # (spec says n>=1, but be safe)

    /* ------------------------------------------------------------
     * Check whether we have AVX (256-bit YMM registers).  CPUID
     * leaf 1, ECX bit 28 = AVX.  We do the test once per call –
     * the overhead is tiny compared with the dot product itself.
     * ------------------------------------------------------------ */
    pushq   %rbx                      # preserve callee-saved
    movl    $1, %eax
    cpuid
    bt      $28, %ecx                 # AVX bit
    popq    %rbx
    jc      .Lhave_avx                # jump if AVX supported

    /* ========================= SSE2 path ========================= */
    xorpd   %xmm0, %xmm0              # sum = 0
    xorpd   %xmm1, %xmm1              # sum2 = 0 (second accumulator)
    movq    %rdi, %rcx                # rcx = n
    shrq    $1, %rcx                  # rcx = n/2 (pairs)
    jz      .Lsse_odd                 # n == 1 ?

.Lsse_loop:
    movupd  (%rsi), %xmm2             # load 2 x
    movupd  (%rdx), %xmm3             # load 2 y
    mulpd   %xmm3, %xmm2              # x*y
    addpd   %xmm2, %xmm0              # accumulate into sum
    addq    $16, %rsi
    addq    $16, %rdx
    movupd  (%rsi), %xmm2             # next 2 x
    movupd  (%rdx), %xmm3             # next 2 y
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm1              # accumulate into sum2
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lsse_loop

    /* horizontal add of the two accumulators */
    addpd   %xmm1, %xmm0
    haddpd  %xmm0, %xmm0              # xmm0[0] = total sum

    /* handle odd element if n was odd */
    testb   $1, %dil
    jz      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    jmp     .Ldone

.Lsse_odd:                            # n == 1
    movsd   (%rsi), %xmm0
    mulsd   (%rdx), %xmm0
    jmp     .Ldone

    /* ========================= AVX / AVX2 path ========================= */
.Lhave_avx:
    vxorpd  %ymm0, %ymm0, %ymm0       # sum0
    vxorpd  %ymm1, %ymm1, %ymm1       # sum1
    vxorpd  %ymm2, %ymm2, %ymm2       # sum2
    vxorpd  %ymm3, %ymm3, %ymm3       # sum3
    movq    %rdi, %rcx                # rcx = n
    shrq    $4, %rcx                  # rcx = n/4 (quads)
    jz      .Lavx_tail                # n < 4 ?

.Lavx_loop:
    vmovupd (%rsi), %ymm4             # load 4 x
    vmovupd (%rdx), %ymm5             # load 4 y
    vmulpd  %ymm5, %ymm4, %ymm4       # x*y
    vaddpd  %ymm4, %ymm0, %ymm0       # accumulate
    addq    $32, %rsi
    addq    $32, %rdx

    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $32, %rsi
    addq    $32, %rdx

    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $32, %rsi
    addq    $32, %rdx

    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $32, %rsi
    addq    $32, %rdx

    decq    %rcx
    jnz     .Lavx_loop

    /* combine four ymm accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* horizontal reduction of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] += xmm0[1]
    vperm2f128 $1, %ymm0, %ymm0, %ymm1 # not needed, already reduced

.Lavx_tail:
    /* remaining 0-3 elements handled with scalar SSE2 */
    movq    %rdi, %rcx
    andq    $3, %rcx                  # rcx = n % 4
    jz      .Ldone
    vzeroupper                        # transition to SSE

.Lavx_scalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lavx_scalar_loop

.Ldone:
    ret

.Lreturn_zero:
    xorpd   %xmm0, %xmm0
    ret

.size dot, .-dot
