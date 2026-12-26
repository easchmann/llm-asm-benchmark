.text
.globl scal
.type scal, @function

scal:
    /* Arguments:
     *   RDI = n (long)
     *   XMM0 = a (double)
     *   RSI = x (double *)
     */

    /* Broadcast scalar a to all 4 lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* Vector loop: process 4 elements per iteration (256-bit = 4 doubles) */
    mov     %rdi, %rcx        /* RCX = n */
    shr     $2, %rcx          /* RCX = n / 4 (floor) */
    test    %rcx, %rcx
    jz      .Lsca_remainder   /* Skip vector loop if n < 4 */

.Lvec_loop:
    vmovupd (%rsi), %ymm1     /* Load 4 doubles (unaligned) */
    vmulpd  %ymm0, %ymm1, %ymm1  /* Multiply by broadcasted a */
    vmovupd %ymm1, (%rsi)     /* Store back 4 doubles */
    add     $32, %rsi         /* Advance pointer by 32 bytes (4 * 8) */
    dec     %rcx
    jnz     .Lvec_loop

    /* Scalar remainder loop: process 0-3 remaining elements */
.Lsca_remainder:
    mov     %rdi, %rax        /* RAX = n */
    and     $3, %rax          /* RAX = n % 4 */
    test    %rax, %rax
    jz      .Lend             /* No remainder */

.Lsca_loop:
    movsd   (%rsi), %xmm1     /* Load one double */
    mulsd   %xmm0, %xmm1      /* Multiply by a (still in XMM0) */
    movsd   %xmm1, (%rsi)     /* Store back */
    add     $8, %rsi          /* Advance by 8 bytes */
    dec     %rax
    jnz     .Lsca_loop

.Lend:
    ret

.size scal, .-scal
