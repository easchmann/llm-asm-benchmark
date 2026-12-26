.text
.globl scal
.type scal, @function
scal:
    /* System V calling convention:
     *   rdi = n (long)
     *   rsi = x (double *)
     *   xmm0 = a (double)
     */

    /* Broadcast scalar a to all four lanes of ymm0 */
    vbroadcastsd ymm0, xmm0

    /* rax = n & -4  (largest multiple of 4 <= n) */
    mov rax, rdi
    and rax, -4

    /* rcx = element index i */
    xor rcx, rcx

.vector_loop:
    cmp rcx, rax
    jge .scalar_loop

    /* Load 4 doubles (256 bits) from x + i*8 */
    vmovupd ymm1, [rsi + rcx*8]
    /* Multiply by a */
    vmulpd ymm1, ymm1, ymm0
    /* Store back */
    vmovupd [rsi + rcx*8], ymm1

    add rcx, 4
    jmp .vector_loop

.scalar_loop:
    cmp rcx, rdi
    jge .end

    /* Load one double */
    vmovsd xmm1, [rsi + rcx*8]
    /* Multiply by a (low lane of xmm0) */
    vmulsd xmm1, xmm1, xmm0
    /* Store back */
    vmovsd [rsi + rcx*8], xmm1

    inc rcx
    jmp .scalar_loop

.end:
    vzeroupper
    ret
.size scal, .-scal
