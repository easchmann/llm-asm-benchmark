/* double dot(long n, const double *x, const double *y)
 * AVX2 implementation with SSE2 remainder handling.
 * System V AMD64 ABI: n in RDI, x in RSI, y in RDX, returns in XMM0.
 */
#include <sys/asm.h>  // For ENTRY/END macros if available; otherwise use .globl/.type

.section .text
.globl dot
.type dot, @function
dot:
    /* RDI = n, RSI = x, RDX = y */
    mov     %rdi, %rax            # rax = n
    shr     $2, %rax              # rax = n / 4 (vector iteration count)
    and     $3, %rdi              # rdi = n % 4 (remainder count)

    vxorpd  %ymm1, %ymm1, %ymm1   # zero vector accumulator (ymm1)

    test    %rax, %rax
    jz      1f                    # skip vector loop if n < 4

    .p2align 4
.loop_vector:
    vmovupd (%rsi), %ymm2         # load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm3         # load 4 doubles from y
    vmulpd  %ymm2, %ymm3, %ymm2   # ymm2 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1   # accumulate
    add     $32, %rsi             # advance x by 4*8 = 32 bytes
    add     $32, %rdx             # advance y by 32 bytes
    dec     %rax
    jnz     .loop_vector

1:  /* Horizontal reduction of ymm1 -> xmm1 (low 64 bits hold sum) */
    vextractf128 $1, %ymm1, %xmm2 # high 128 bits (lanes 2,3) -> xmm2
    vaddpd       %xmm2, %xmm1, %xmm1  # add low 128 (lanes 0,1) + high 128
    vhaddpd      %xmm1, %xmm1, %xmm1  # horizontal add -> xmm1[0] = total sum

    /* Remainder loop (0..3 elements) */
    mov     %rdi, %rcx            # rcx = remainder count
    test    %rcx, %rcx
    jz      2f

    .p2align 4
.loop_scalar:
    movsd   (%rsi), %xmm2         # load x[i]
    mulsd   (%rdx), %xmm2         # multiply by y[i]
    addsd   %xmm2, %xmm1          # accumulate into scalar sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .loop_scalar

2:  /* Return result in xmm0 */
    movapd  %xmm1, %xmm0
    ret

.size dot, .-dot
