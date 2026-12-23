/*  void scal(long n, double a, double *x)
 *
 *  x[i] <- a * x[i]  for i = 0 .. n-1
 *
 *  System V AMD64: n in RDI, a in XMM0, x in RSI.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    /* RAX = tail = n & 3 */
    mov     %rdi, %rax
    and     $3, %eax

    /* RDI = blocks = n >> 2 */
    shr     $2, %rdi

    /* Broadcast scalar a into all four lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* RDX = end pointer for vector loop: x + 32*blocks */
    mov     %rdi, %rdx
    shl     $5, %rdx
    add     %rsi, %rdx

    /* ---- Vector main loop: 4 doubles per iteration ---- */
.Lvec_loop:
    cmp     %rdx, %rsi
    je      .Ltail
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    add     $32, %rsi
    cmp     %rdx, %rsi
    jne     .Lvec_loop

    /* ---- Scalar tail loop: 1 double per iteration ---- */
.Ltail:
    test    %rax, %rax
    jz      .Ldone
.Ltail_loop:
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    dec     %rax
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
