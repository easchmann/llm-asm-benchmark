.text
.globl scal
.type scal, @function

scal:
    /* 
     * void scal(long n, double a, double *x)
     * RDI = n (number of elements)
     * XMM0 = a (scalar multiplier)
     * RSI = x (pointer to array)
     */

    /* Compute vector loop count (n/4) and remainder (n%4) */
    mov     rax, rdi            # copy n to rax
    shr     rax, 2              # rax = n / 4
    mov     rcx, rax            # rcx = vector loop counter
    and     rdi, 3              # rdi = n % 4 (0-3), reuse RDI for remainder

    /* Broadcast scalar 'a' to all 4 lanes of YMM0 */
    vbroadcastsd ymm0, xmm0     # ymm0 = [a, a, a, a]

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    test    rcx, rcx
    jz      .Lremainder

.Lvec_loop:
    vmovupd ymm1, [rsi]         # load 4 doubles from x (unaligned)
    vmulpd  ymm1, ymm1, ymm0    # multiply by a
    vmovupd [rsi], ymm1         # store 4 doubles back to x (unaligned)
    add     rsi, 32             # advance pointer by 32 bytes (4 * 8)
    dec     rcx
    jnz     .Lvec_loop

    /* Remainder loop: process 0-3 elements */
.Lremainder:
    test    rdi, rdi
    jz      .Ldone

.Lscalar_loop:
    movsd   xmm1, [rsi]         # load one double
    mulsd   xmm1, xmm0          # multiply by a (low 64 bits of xmm0)
    movsd   [rsi], xmm1         # store one double
    add     rsi, 8              # advance pointer by 8 bytes
    dec     rdi
    jnz     .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
