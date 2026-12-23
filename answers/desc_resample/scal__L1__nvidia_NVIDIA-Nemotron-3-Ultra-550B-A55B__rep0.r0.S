/* 
 * void scal(long n, double a, double *x)
 * 
 * Scales vector x of length n by scalar a: x[i] = a * x[i]
 * 
 * System V AMD64 ABI:
 *   rdi = n (long)
 *   xmm0 = a (double)
 *   rsi = x (double*)
 */
.text
.globl scal
.type scal, @function
.align 16

scal:
    /* Broadcast scalar 'a' to vector registers */
    vbroadcastsd    %xmm0, %ymm0        # ymm0 = {a, a, a, a} (AVX)
    vbroadcastsd    %xmm0, %xmm1        # xmm1 = {a, a}       (AVX) for cleanup

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    mov             %rdi, %rcx          # rcx = n
    shr             $2, %rcx            # rcx = n / 4
    jz              .Lcleanup           # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd         (%rsi), %ymm2       # load 4 doubles (unaligned)
    vmulpd          %ymm0, %ymm2, %ymm2 # multiply by a
    vmovupd         %ymm2, (%rsi)       # store 4 doubles
    add             $32, %rsi           # advance pointer by 4*8 bytes
    dec             %rcx
    jnz             .Lvector_loop

    /* Cleanup: handle remaining 0-3 elements */
.Lcleanup:
    and             $3, %rdi            # rdi = n % 4
    jz              .Ldone              # no remainder

    cmp             $2, %rdi
    jl              .Lscalar_one        # if remainder == 1

    /* Process 2 elements using XMM (128-bit) */
    vmovupd         (%rsi), %xmm2       # load 2 doubles
    vmulpd          %xmm1, %xmm2, %xmm2 # multiply by a
    vmovupd         %xmm2, (%rsi)       # store 2 doubles
    add             $16, %rsi           # advance pointer by 2*8 bytes
    sub             $2, %rdi            # remainder -= 2

.Lscalar_one:
    test            %rdi, %rdi
    jz              .Ldone              # if remainder == 0

    /* Process final single element using scalar instruction */
    vmovsd          (%rsi), %xmm2       # load 1 double
    vmulsd          %xmm0, %xmm2, %xmm2 # multiply low 64 bits by a
    vmovsd          %xmm2, (%rsi)       # store 1 double

.Ldone:
    vzeroupper                        # clear upper YMM state for SSE compatibility
    ret

.size scal, .-scal
