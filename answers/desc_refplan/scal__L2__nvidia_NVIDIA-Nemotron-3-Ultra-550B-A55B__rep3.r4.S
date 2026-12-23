/*
 * void scal(long n, double a, double *x)
 *
 * x = a * x  (in-place scaling of a double-precision vector of length n)
 * System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rsi.
 * AVX (256-bit) vector loop processes 4 doubles per iteration.
 * Tail loop handles 1-3 remaining elements with scalar instructions.
 */

.globl scal
.type scal, @function

scal:
    /* Broadcast scalar a (in xmm0) to all four lanes of ymm0 using AVX instructions.
     * vbroadcastsd is AVX2; use vmovddup + vinsertf128 for AVX compatibility. */
    vmovddup    %xmm0, %xmm1          # xmm1 = [a, a]
    vxorpd      %ymm0, %ymm0, %ymm0   # zero ymm0
    vinsertf128 $0, %xmm1, %ymm0, %ymm0  # low 128 bits = xmm1
    vinsertf128 $1, %xmm1, %ymm0, %ymm0  # high 128 bits = xmm1 -> ymm0 = [a,a,a,a]

    /* Compute number of elements in the vector part (multiple of 4). */
    mov     %rdi, %rax            /* rax = n */
    and     $-4, %rax             /* rax = n_vec (multiple of 4) */

    /* Initialize byte offset to 0 for both vector and scalar paths. */
    xor     %rdx, %rdx            /* rdx = 0 */

    jz      .Lscalar              /* if n < 4, skip vector loop */

    /* Vector loop: process 4 doubles per iteration. */
    mov     %rax, %rcx            /* rcx = n_vec */
    shr     $2, %rcx              /* rcx = n_vec / 4 (iteration count) */

.Lvector:
    vmovupd (%rsi,%rdx), %ymm1    /* load 4 doubles */
    vmulpd  %ymm0, %ymm1, %ymm1   /* multiply by a */
    vmovupd %ymm1, (%rsi,%rdx)    /* store back */
    add     $32, %rdx             /* advance by 32 bytes (4 doubles) */
    dec     %rcx
    jnz     .Lvector

    /* Tail loop: process remaining 0-3 elements. */
.Lscalar:
    sub     %rax, %rdi            /* rdi = n - n_vec (0..3) */
    jz      .Ldone                /* none left */

    /* rdi is now 1, 2, or 3. Use scalar instructions with xmm0 (low lane = a). */
    /* rdx holds byte offset of first remaining element (n_vec * 8) */
.Lscalar_loop:
    vmulsd  (%rsi,%rdx), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi,%rdx)
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                    /* clean upper YMM state for SSE callers */
    ret

.size scal, .-scal
