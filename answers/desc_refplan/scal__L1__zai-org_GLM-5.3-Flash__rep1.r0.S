    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    /* System V: rdi = n, xmm0 = a, rsi = x                       */
    /* Only caller-saved registers are used.                      */

    /* ymm0 = {a, a, a, a}; low lane of xmm0 remains a */
    vbroadcastsd %xmm0, %ymm0

    /* rax = n & -4  (number of elements handled by the vector part) */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* rcx = byte pointer running through x */
    movq    %rsi, %rcx

    /* rdx = x + 8*(n & -4) : end of the vector part */
    leaq    (%rsi,%rax,8), %rdx

    /* -------- vector loop: 4 doubles per iteration -------- */
    .p2align 4
.Lvec_loop:
    cmpq    %rdx, %rcx
    jae     .Ltail
    vmovups (%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovups %ymm1, (%rcx)
    addq    $32, %rcx
    jmp     .Lvec_loop

    /* -------- scalar tail loop: 1 double per iteration -------- */
    /* rdi still holds n; rdx = x + 8*n : end of the array        */
    .p2align 4
.Ltail:
    leaq    (%rsi,%rdi,8), %rdx
.Lscalar_loop:
    cmpq    %rdx, %rcx
    jae     .Ldone
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    addq    $8, %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
