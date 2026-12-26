.section .text
.align 16
.globl histogram
.type histogram, @function

histogram:
    /* Zero the histogram array using AVX2 (4 elements per iteration) */
    mov     %rcx, %r8            /* r8 = hist */
    mov     %rdx, %r9            /* r9 = nbins */
    mov     %r9, %r10
    and     $3, %r10             /* r10 = nbins % 4 */
    shr     $2, %r9              /* r9 = nbins / 4 */
    vxorpd  %ymm0, %ymm0, %ymm0  /* ymm0 = 0 */
    xor     %r11, %r11           /* r11 = index */

.zero_vec_loop:
    test    %r9, %r9
    jz      .zero_scalar_loop
    vmovdqu %ymm0, (%r8, %r11, 8)
    add     $4, %r11
    dec     %r9
    jnz     .zero_vec_loop

.zero_scalar_loop:
    test    %r10, %r10
    jz      .zero_done
    movq    $0, (%r8, %r11, 8)
    inc     %r11
    dec     %r10
    jnz     .zero_scalar_loop

.zero_done:
    /* Count elements: process 4 data elements per iteration using AVX2 loads */
    mov     %rdi, %r8            /* r8 = n */
    mov     %rsi, %r9            /* r9 = data pointer */
    mov     %rcx, %r10           /* r10 = hist pointer */
    mov     %r8, %r11
    and     $3, %r11             /* r11 = n % 4 */
    shr     $2, %r8              /* r8 = n / 4 */
    test    %r8, %r8
    jz      .scalar_count

.vec_count_loop:
    vmovdqu (%r9), %ymm0         /* load 4 longs from data */
    vextracti128 $1, %ymm0, %xmm1  /* upper 128 bits to xmm1 */
    vpextrq $0, %xmm0, %rax
    incq    (%r10, %rax, 8)
    vpextrq $1, %xmm0, %rax
    incq    (%r10, %rax, 8)
    vpextrq $0, %xmm1, %rax
    incq    (%r10, %rax, 8)
    vpextrq $1, %xmm1, %rax
    incq    (%r10, %rax, 8)
    add     $32, %r9             /* advance data pointer by 4*8 bytes */
    dec     %r8
    jnz     .vec_count_loop

.scalar_count:
    test    %r11, %r11
    jz      .done
.scalar_loop:
    mov     (%r9), %rax
    incq    (%r10, %rax, 8)
    add     $8, %r9
    dec     %r11
    jnz     .scalar_loop

.done:
    vzeroupper
    ret

.size histogram, .-histogram
