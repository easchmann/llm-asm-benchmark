/*
 * double nrm2(long n, const double *x)
 * x86-64, AT&T syntax, System V ABI
 * Computes sqrt(sum(x[i]^2))
 */

    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    /*
     * On entry:
     *   rdi = n
     *   rsi = x
     *
     * Strategy:
     *   1. Compute q = n / 4, r = n % 4
     *   2. Vector loop: process 4 doubles per iteration using AVX (ymm registers)
     *   3. Scalar loop: process remaining r doubles
     *   4. Compute square root and return in xmm0
     */

    /* Compute q and r */
    mov    %rdi, %rcx        /* rcx = n */
    and    $-4, %rcx          /* rcx = n - (n % 4) = 4*q */
    sub    %rcx, %rdi         /* rdi = n - 4*q = r */
    shr    $2, %rcx           /* rcx = q (number of 4-element blocks) */

    /* Initialize accumulators */
    vxorpd %ymm0, %ymm0      /* ymm0 = 0.0 (vector accumulator) */
    vxorpd %xmm1, %xmm1      /* xmm1 = 0.0 (scalar accumulator for remainder) */

    /* Vector loop: process 4 doubles at a time */
    test   %rcx, %rcx
    je     .Lno_vector_loop

.Lvector_loop:
    vmovupd %ymm2, (%rsi)    /* Load 4 doubles from x into ymm2 */
    vmulpd  %ymm2, %ymm2, %ymm3  /* ymm3 = ymm2 * ymm2 */
    vaddpd  %ymm3, %ymm0, %ymm0  /* ymm0 += ymm3 */
    add     $32, %rsi        /* Advance pointer by 4 doubles (32 bytes) */
    dec     %rcx
    jne     .Lvector_loop

    /* Reduce ymm0 (4 doubles) to xmm1 (scalar accumulator) */
    vmovupd %xmm2, %ymm0     /* xmm2 = lower 128 bits of ymm0 (elements 0, 1) */
    vextractf128 %xmm3, %ymm0, 1  /* xmm3 = upper 128 bits of ymm0 (elements 2, 3) */
    vaddpd  %xmm3, %xmm2, %xmm2  /* xmm2 = [x[0]^2+x[1]^2, x[2]^2+x[3]^2] */
    /* Reduce xmm2 to a single scalar: xmm2[0] + xmm2[1] */
    vmovhlps %xmm3, %xmm2, %xmm3  /* xmm3 = [xmm2[1], xmm2[3]] but we only need element 1 */
    /* Actually, let's use a simpler approach: */
    /* xmm2[0] and xmm2[1] are the two sums. Add them. */
    movsd   %xmm2, %xmm3     /* Copy xmm2 to xmm3 */
    shufps  $0x55, %xmm3, %xmm3  /* Reorder: [xmm3[1], xmm3[1], xmm3[3], xmm3[3]] */
    vaddsd  %xmm3, %xmm2, %xmm2  /* xmm2[0] += xmm2[1] */
    vaddsd  %xmm2, %xmm1, %xmm1  /* xmm1 = scalar accumulator + vector sum */

    /* Scalar loop for remaining r elements */
    test   %rdi, %rdi
    je     .Ldone_scalar

.Lscalar_loop:
    vmovsd  %xmm2, (%rsi)    /* Load double from x into xmm2 */
    vmulsd  %xmm2, %xmm2, %xmm2  /* xmm2 = xmm2 * xmm2 */
    vaddsd  %xmm2, %xmm1, %xmm1  /* xmm1 += xmm2 */
    add     $8, %rsi         /* Advance pointer by 1 double (8 bytes) */
    dec     %rdi
    jne     .Lscalar_loop

.Ldone_scalar:
    /* Compute square root */
    vsqrtsd %xmm1, %xmm1     /* xmm1 = sqrt(xmm1) */
    vmovsd  %xmm1, %xmm0     /* Move result to xmm0 for return */

    ret

.Lno_vector_loop:
    /* Skip to scalar loop if no vector iterations */
    jmp    .Lscalar_loop

    .size nrm2, .-nrm2
