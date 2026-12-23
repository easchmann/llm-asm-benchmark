.code64
.text
.globl scal
.type scal, @function

scal:
    /* 
     * void scal(long n, double a, double *x)
     * %rdi = n (number of elements)
     * %xmm0 = a (scalar multiplier)
     * %rsi = x (pointer to array)
     */

    /* Compute vector loop count (n/4) and remainder (n%4) */
    movq    %rdi, %rax            # copy n to rax
    shrq    $2, %rax              # rax = n / 4
    movq    %rax, %rcx            # rcx = vector loop counter
    andq    $3, %rdi              # rdi = n % 4 (0-3), reuse RDI for remainder

    /* Broadcast scalar 'a' to all 4 lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a]

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    testq   %rcx, %rcx
    jz      .Lremainder

.Lvec_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # multiply by a (ymm1 = ymm1 * ymm0)
    vmovupd %ymm1, (%rsi)         # store 4 doubles back to x (unaligned)
    addq    $32, %rsi             # advance pointer by 32 bytes (4 * 8)
    decq    %rcx
    jnz     .Lvec_loop

    /* Remainder loop: process 0-3 elements */
.Lremainder:
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1         # load one double
    mulsd   %xmm0, %xmm1          # multiply by a (xmm1 = xmm1 * xmm0)
    movsd   %xmm1, (%rsi)         # store one double
    addq    $8, %rsi              # advance pointer by 8 bytes
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
