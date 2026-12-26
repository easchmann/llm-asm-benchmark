    .text
    .globl scal
    .type scal, @function
scal:
    /* rdi = n (long, >= 1) */
    /* xmm0 = a (double)     */
    /* rsi = x (double *)    */

    /* Broadcast a into all 4 lanes of ymm1 */
    vbroadcastsd %xmm0, %ymm1

    /* rdx = total_bytes = n * 8 */
    movq %rdi, %rdx
    shlq $3, %rdx

    /* rcx = byte offset = 0 */
    xorq %rcx, %rcx

    /* If fewer than 4 elements remain in total, go straight to scalar tail */
    cmpq $32, %rdx
    jb .Ltail

    /* Vector loop: 4 doubles (32 bytes) per iteration */
.Lvloop:
    vmovupd (%rsi,%rcx), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rcx)

    addq $32, %rcx

    /* continue while rcx + 32 <= total_bytes */
    leaq 32(%rcx), %rax
    cmpq %rdx, %rax
    jbe .Lvloop

.Ltail:
    /* if rcx == total_bytes, all elements are done */
    cmpq %rcx, %rdx
    je .Ldone

    /* Scalar tail: handle remaining 1..3 elements */
.Lsloop:
    vmovsd (%rsi,%rcx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx)
    addq $8, %rcx
    cmpq %rcx, %rdx
    jne .Lsloop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
