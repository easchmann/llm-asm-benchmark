/* scal: Scale an array of doubles in-place.
   void scal(long n, double a, double *x);
   - n >= 1
   - x has n elements
   - Uses AVX2 if available, otherwise falls back to scalar. */

    .text
    .globl  scal
    .type   scal, @function

scal:
    /* Load arguments:
       rdi = n
       xmm0 = a
       rsi = x */

    /* Broadcast a into all lanes of ymm0 (AVX2) */
    vbroadcastsd %xmm0, %ymm0

    /* Compute number of full 4-element blocks */
    movq    %rdi, %rdx
    andq    $-4, %rdx           /* rdx = n & ~3 */

    xorq    %rcx, %rcx          /* i = 0 */

    /* If no full block, go directly to scalar tail */
    testq   %rdx, %rdx
    jz      .Lscalar

.Lvector_loop:
    /* Load 4 doubles (32 bytes, unaligned) */
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jne     .Lvector_loop

.Lscalar:
    /* Handle remaining elements (0-3) */
    cmpq    %rcx, %rdi
    jle     .Ldone

.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
