.text
.globl scal
.type scal, @function
scal:
    /* rdi = n, rsi = x, xmm0 = a */

    /* Broadcast a to all 4 lanes of ymm0 */
    vbroadcastsd ymm0, xmm0

    /* rax = n & -4 (largest multiple of 4 <= n) */
    mov rax, rdi
    and rax, -4

    /* rcx = loop index i */
    xor rcx, rcx

.Lvector_loop:
    cmp rcx, rax
    jge .Lscalar_loop

    /* Load 4 doubles from x + 8*rcx */
    vmovupd ymm1, (%rsi, %rcx, 8)

    /* Multiply by a (broadcast in ymm0) */
    vmulpd ymm1, ymm1, ymm0

    /* Store back to x + 8*rcx */
    vmovupd (%rsi, %rcx, 8), ymm1

    /* Increment index by 4 */
    add rcx, 4
    jmp .Lvector_loop

.Lscalar_loop:
    cmp rcx, rdi
    jge .Ldone

    /* Load single double */
    vmovsd xmm1, (%rsi, %rcx, 8)

    /* Multiply by a (low lane of ymm0 / xmm0) */
    vmulsd xmm1, xmm1, xmm0

    /* Store back */
    vmovsd (%rsi, %rcx, 8), xmm1

    inc rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
