.text
.globl scal
.type scal, @function
scal:
    /* System V calling convention:
     *   %rdi = n (long)
     *   %rsi = x (double *)
     *   %xmm0 = a (double)
     */

    /* Broadcast scalar a to all four lanes of %ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* %rax = n & -4  (largest multiple of 4 <= n) */
    mov %rdi, %rax
    and $~3, %rax          /* -4 = ~3 */

    /* %rcx = element index i */
    xor %rcx, %rcx

.vector_loop:
    cmp %rax, %rcx
    jge .scalar_loop

    /* Load 4 doubles (256 bits) from x + i*8 */
    vmovupd (%rsi, %rcx, 8), %ymm1
    /* Multiply by a */
    vmulpd %ymm0, %ymm1, %ymm1
    /* Store back */
    vmovupd %ymm1, (%rsi, %rcx, 8)

    add $4, %rcx
    jmp .vector_loop

.scalar_loop:
    cmp %rdi, %rcx
    jge .end

    /* Load one double */
    vmovsd (%rsi, %rcx, 8), %xmm1
    /* Multiply by a (low lane of %xmm0) */
    vmulsd %xmm0, %xmm1, %xmm1
    /* Store back */
    vmovsd %xmm1, (%rsi, %rcx, 8)

    inc %rcx
    jmp .scalar_loop

.end:
    vzeroupper
    ret
.size scal, .-scal
