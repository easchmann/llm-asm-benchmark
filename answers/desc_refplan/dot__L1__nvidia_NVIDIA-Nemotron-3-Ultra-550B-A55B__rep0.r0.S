/* dot.S - AVX dot product for double */
#include <stddef.h>

.text
.globl dot
.type dot, @function
.align 16

dot:
    /* Arguments: rdi = n, rsi = x, rdx = y */
    /* Return value in xmm0 */

    vxorpd   %ymm0, %ymm0, %ymm0          # clear vector accumulator
    mov      %rdi, %rax                   # rax = n
    and      $-4, %rax                    # rax = n & -4 (largest multiple of 4 <= n)
    xor      %rcx, %rcx                   # rcx = i = 0

    test     %rax, %rax
    je       .Lscalar_start               # skip vector loop if n < 4

.Lvector_loop:
    vmovupd  (%rsi,%rcx,8), %ymm1         # load x[i..i+3]
    vmulpd   (%rdx,%rcx,8), %ymm1, %ymm1  # multiply by y[i..i+3]
    vaddpd   %ymm1, %ymm0, %ymm0          # accumulate
    add      $4, %rcx                     # i += 4
    cmp      %rax, %rcx
    jl       .Lvector_loop

.Lscalar_start:
    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1         # upper 128 bits -> xmm1
    vaddpd   %xmm1, %xmm0, %xmm0          # add upper to lower (now two partial sums in xmm0)
    vhaddpd  %xmm0, %xmm0, %xmm0          # horizontal add: xmm0[0] += xmm0[1]

    /* Scalar remainder loop: i from rcx (multiple of 4) to n-1 */
    cmp      %rdi, %rcx
    jge      .Ldone

.Lscalar_loop:
    vmovsd   (%rsi,%rcx,8), %xmm1         # load x[i]
    vmulsd   (%rdx,%rcx,8), %xmm1, %xmm1  # multiply by y[i]
    vaddsd   %xmm1, %xmm0, %xmm0          # accumulate
    inc      %rcx
    cmp      %rdi, %rcx
    jl       .Lscalar_loop

.Ldone:
    vzeroupper                            # clean upper YMM state
    ret

.size dot, .-dot
