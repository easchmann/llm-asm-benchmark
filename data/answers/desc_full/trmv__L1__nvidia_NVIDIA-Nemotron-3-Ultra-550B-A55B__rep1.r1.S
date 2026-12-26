/* trmv.S - AVX2 implementation of lower triangular matrix-vector multiplication */
/* y = L * x, where L is n x n row-major lower triangular (including diagonal) */

.section .text
.align 16
.globl trmv
.type trmv, @function

trmv:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n (long)
     *   rsi = L (const double *)
     *   rdx = x (const double *)
     *   rcx = y (double *)
     */
    mov     %rdi, %r8            /* r8 = n */
    mov     %rsi, %r9            /* r9 = row_ptr = L */
    mov     %rdx, %r10           /* r10 = x_ptr = x */
    mov     %rcx, %r11           /* r11 = y_ptr = y */
    xor     %rax, %rax           /* rax = i = 0 */

    test    %r8, %r8
    jle     .Ldone               /* n >= 1 per spec, but be safe */

.Louter_loop:
    vxorpd  %ymm0, %ymm0, %ymm0  /* vector accumulator = 0 */
    xorpd   %xmm1, %xmm1         /* scalar accumulator = 0 */
    xor     %rdx, %rdx           /* rdx = j = 0 */

    /* Vectorized part: process 4 doubles per iteration while j <= i-3 */
    cmp     $3, %rax
    jl      .Lscalar_part        /* if i < 3, skip vector loop */

    mov     %rax, %rcx
    sub     $3, %rcx             /* rcx = i - 3 */

.Lvector_loop:
    cmp     %rcx, %rdx
    jg      .Lscalar_part        /* exit if j > i-3 */

    vmovupd (%r9,%rdx,8), %ymm1  /* load 4 elements from L row */
    vmovupd (%r10,%rdx,8), %ymm2 /* load 4 elements from x */
    vmulpd  %ymm2, %ymm1, %ymm1  /* ymm1 = L * x */
    vaddpd  %ymm1, %ymm0, %ymm0  /* accumulate */
    add     $4, %rdx             /* j += 4 */
    jmp     .Lvector_loop

.Lscalar_part:
    /* Scalar remainder loop for j from current value to i */
    cmp     %rax, %rdx
    jg      .Lhorizontal_add     /* exit if j > i */

    movsd   (%r9,%rdx,8), %xmm2  /* L[i][j] */
    mulsd   (%r10,%rdx,8), %xmm2 /* * x[j] */
    addsd   %xmm2, %xmm1         /* scalar sum */
    inc     %rdx
    jmp     .Lscalar_part

.Lhorizontal_add:
    /* Reduce the 4 elements in ymm0 to a scalar and add to xmm1 */
    vextractf128 $1, %ymm0, %xmm2   /* high 128 bits (elements 2,3) */
    vaddpd  %xmm2, %xmm0, %xmm0     /* xmm0 = [e0+e2, e1+e3] */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[63:0] = (e0+e2)+(e1+e3) = total sum */
    addsd   %xmm0, %xmm1            /* add vector sum to scalar sum */

    /* Store result y[i] */
    movsd   %xmm1, (%r11,%rax,8)

    /* Advance to next row */
    lea     (%r9,%r8,8), %r9        /* row_ptr += n * 8 */
    inc     %rax                    /* i++ */
    cmp     %r8, %rax
    jl      .Louter_loop

.Ldone:
    vzeroupper                      /* avoid AVX-SSE transition penalty */
    ret

.size trmv, .-trmv
