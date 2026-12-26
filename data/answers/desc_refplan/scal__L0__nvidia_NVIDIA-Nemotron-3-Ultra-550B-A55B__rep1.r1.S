.text
.globl scal
.type scal, @function
scal:
    /* rdi = n, rsi = x, xmm0 = a */

    /* Broadcast a to all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* rax = n & -4 (largest multiple of 4 <= n) */
    mov %rdi, %rax
    and $-4, %rax

    /* rcx = loop index i */
    xor %rcx, %rcx

.Lvector_loop:
    cmp %rax, %rcx
    jge .Lscalar_loop

    /* Load 4 doubles from x + 8*rcx */
    vmovupd (%rsi, %rcx, 8), %ymm1

    /* Multiply by a (broadcast in ymm0) */
    vmulpd %ymm1, %ymm0, %ymm1

    /* Store back to x + 8*rcx */
    vmovupd %ymm1, (%rsi, %rcx, 8)

    /* Increment index by 4 */
    add $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    cmp %rdi, %rcx
    jge .Ldone

    /* Load single double */
    vmovsd (%rsi, %rcx, 8), %xmm1

    /* Multiply by a (low lane of ymm0 / xmm0) */
    vmulsd %xmm1, %xmm0, %xmm1

    /* Store back */
    vmovsd %xmm1, (%rsi, %rcx, 8)

    inc %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
