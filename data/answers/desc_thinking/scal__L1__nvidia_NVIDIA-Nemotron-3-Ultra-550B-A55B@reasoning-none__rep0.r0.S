/* scal.S
 * Scales a vector x by a scalar a: x[i] = a * x[i] for i=0..n-1
 * System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rsi
 * Uses AVX2 (256-bit YMM) for 4 doubles per iteration, SSE2 for remainder.
 */

.file   "scal.c"
.text
.globl  scal
.type   scal, @function
.align  16
scal:
    /* Prologue */
    testq   %rdi, %rdi          # if n == 0, nothing to do (n>=1 per spec, but safe)
    jle     .Ldone

    /* Broadcast scalar a to all lanes of a YMM register */
    vbroadcastsd  %xmm0, %ymm0  # ymm0 = {a,a,a,a}

    /* Compute number of 4-element chunks and remainder */
    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n / 4 (chunk count)
    je      .Lremainder         # if n < 4, skip vector loop

    /* Align destination pointer to 32-byte boundary if beneficial.
       Since we don't know alignment of x, we just use unaligned loads/stores.
       vmovupd works for both aligned and unaligned. */
.Lvector_loop:
    vmovupd (%rsi), %ymm1       # load 4 doubles from x
    vmulpd  %ymm0, %ymm1, %ymm1 # multiply by a
    vmovupd %ymm1, (%rsi)       # store back to x
    addq    $32, %rsi           # advance pointer by 32 bytes (4 doubles)
    decq    %rcx
    jne     .Lvector_loop

.Lremainder:
    /* Handle remaining 0..3 elements with scalar SSE2 */
    andq    $3, %rdi            # rdi = n % 4
    je      .Ldone

    /* Use xmm1 for scalar loop; keep a in xmm0 (already there) */
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1       # load one double
    vmulsd  %xmm0, %xmm1, %xmm1 # multiply by a
    vmovsd  %xmm1, (%rsi)       # store back
    addq    $8, %rsi            # advance by 8 bytes
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper                  # clear upper YMM state for ABI compatibility
    ret

.size   scal, .-scal
.ident  "GCC: (Ubuntu 11.4.0-1ubuntu1~22.04) 11.4.0"
.section .note.GNU-stack,"",@progbits
