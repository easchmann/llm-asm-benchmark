/* AXPY: y += a * x for vectors of length n
 * void axpy(long n, double a, const double *x, double *y)
 * rdi = n, xmm0 = a, rsi = x, rdx = y
 */

.globl axpy
.type axpy, @function

axpy:
    /* Check if n <= 0 */
    test    %rdi, %rdi
    jle     .axpy_done

    /* xmm0 already contains the double value a */
    
    xor     %rax, %rax          /* i = 0 */

    /* Check if we can use AVX2 (process 4 doubles at a time) */
    cmp     $4, %rdi
    jl      .axpy_sse2_check

    /* AVX2 path: process 4 doubles at a time using ymm registers */
    vbroadcastsd %xmm0, %ymm0   /* Broadcast a to all 4 doubles in ymm0 */

.axpy_avx2_loop:
    /* Check if we have at least 4 elements left */
    mov     %rdi, %rcx
    sub     %rax, %rcx
    cmp     $4, %rcx
    jl      .axpy_sse2_check

    /* Load 4 elements from x and y */
    vmovupd (%rsi, %rax, 8), %ymm1  /* Load 4 doubles from x */
    vmovupd (%rdx, %rax, 8), %ymm2  /* Load 4 doubles from y */

    /* Multiply x by a and add to y */
    vfmadd231pd %ymm1, %ymm0, %ymm2 /* ymm2 = ymm2 + ymm0 * ymm1 */

    /* Store back to y */
    vmovupd %ymm2, (%rdx, %rax, 8)

    /* Move to next 4 elements */
    add     $4, %rax
    jmp     .axpy_avx2_loop

.axpy_sse2_check:
    vzeroupper              /* Clear upper bits of YMM registers */
    
    /* Check if we have at least 2 elements left */
    mov     %rdi, %rcx
    sub     %rax, %rcx
    cmp     $2, %rcx
    jl      .axpy_scalar_loop

.axpy_sse2_loop:
    /* Check if we have at least 2 elements left */
    mov     %rdi, %rcx
    sub     %rax, %rcx
    cmp     $2, %rcx
    jl      .axpy_scalar_loop

    /* Load 2 elements from x and y (using SSE2, process 2 doubles at a time) */
    movupd  (%rsi, %rax, 8), %xmm1  /* Load 2 doubles from x */
    movupd  (%rdx, %rax, 8), %xmm2  /* Load 2 doubles from y */

    /* Multiply x by a: xmm1 = xmm1 * a (in xmm0) */
    mulpd   %xmm0, %xmm1

    /* Add to y: xmm2 = xmm2 + xmm1 */
    addpd   %xmm1, %xmm2

    /* Store back to y */
    movupd  %xmm2, (%rdx, %rax, 8)

    /* Move to next 2 elements */
    add     $2, %rax
    jmp     .axpy_sse2_loop

.axpy_scalar_loop:
    cmp     %rax, %rdi
    jle     .axpy_done

    /* Load single element from x and y */
    movsd   (%rsi, %rax, 8), %xmm1  /* Load 1 double from x */
    movsd   (%rdx, %rax, 8), %xmm2  /* Load 1 double from y */

    /* Multiply x by a: xmm1 = xmm1 * a (in xmm0) */
    mulsd   %xmm0, %xmm1

    /* Add to y: xmm2 = xmm2 + xmm1 */
    addsd   %xmm1, %xmm2

    /* Store back to y */
    movsd   %xmm2, (%rdx, %rax, 8)

    /* Move to next element */
    add     $1, %rax
    jmp     .axpy_scalar_loop

.axpy_done:
    ret

.size axpy, .-axpy
