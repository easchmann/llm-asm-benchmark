.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Save callee-saved registers used for pointers and loop bounds */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* System V AMD64 ABI register mapping:
     * RDI = n, XMM0 = alpha, XMM1 = beta
     * RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y
     */
    movq    %rcx, %r12        /* r12 = tmp */
    movq    %r9, %r13         /* r13 = y */
    movq    %rdi, %r14        /* r14 = n */
    xorq    %rdi, %rdi        /* rdi = i (row index) */

.outer_loop:
    /* Compute row offset in bytes: i * n * 8 */
    movq    %rdi, %rax
    imulq   %r14, %rax
    shlq    $3, %rax

    /* Row pointers: A + offset, B + offset */
    movq    %rsi, %r9
    addq    %rax, %r9         /* r9 = &A[i][0] */
    movq    %rdx, %r15
    addq    %rax, %r15        /* r15 = &B[i][0] */

    /* Zero vector accumulators for A*x and B*x */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Vectorized inner loop (4 doubles per iteration) */
    movq    %r14, %r10
    shrq    $2, %r10          /* r10 = n / 4 */
    xorq    %r11, %r11        /* r11 = byte offset j*8 */
    jz      .Lvector_done

.Lvector_loop:
    vmovupd (%r8, %r11), %ymm4            /* load x[j:j+3] */
    vmovupd (%r9, %r11), %ymm5            /* load A[i][j:j+3] */
    vfmadd231pd %ymm4, %ymm5, %ymm2       /* accA += x * A */
    vmovupd (%r15, %r11), %ymm5           /* load B[i][j:j+3] */
    vfmadd231pd %ymm4, %ymm5, %ymm3       /* accB += x * B */
    addq    $32, %r11
    decq    %r10
    jnz     .Lvector_loop

.Lvector_done:
    /* Horizontal sum of ymm2 (A*x vector part) -> xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    /* Horizontal sum of ymm3 (B*x vector part) -> xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vshufpd $1, %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    /* Scalar remainder loop for n % 4 elements */
    vxorpd  %xmm4, %xmm4, %xmm4   /* scalar accumulator for A remainder */
    vxorpd  %xmm5, %xmm5, %xmm5   /* scalar accumulator for B remainder */
    movq    %r14, %r10
    andq    $3, %r10              /* r10 = n % 4 */
    jz      .Lremainder_done

.Lscalar_loop:
    vmovsd  (%r8, %r11), %xmm6            /* load x[j] */
    vmovsd  (%r9, %r11), %xmm7            /* load A[i][j] */
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4           /* accumulate A remainder */
    vmovsd  (%r15, %r11), %xmm7           /* load B[i][j] */
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5           /* accumulate B remainder */
    addq    $8, %r11
    decq    %r10
    jnz     .Lscalar_loop

.Lremainder_done:
    /* Add scalar remainder to vector sums */
    vaddsd  %xmm4, %xmm2, %xmm2           /* xmm2 = full A[i]*x */
    vaddsd  %xmm5, %xmm3, %xmm3           /* xmm3 = full B[i]*x */

    /* Store tmp[i] = sum(A[i]*x) */
    vmovsd  %xmm2, (%r12, %rdi, 8)

    /* y[i] = alpha * tmp[i] + beta * (B[i]*x) */
    vmulsd  %xmm0, %xmm2, %xmm4           /* alpha * tmp[i] */
    vmulsd  %xmm1, %xmm3, %xmm5           /* beta * (B[i]*x) */
    vaddsd  %xmm4, %xmm5, %xmm3
    vmovsd  %xmm3, (%r13, %rdi, 8)

    /* Next row */
    incq    %rdi
    cmpq    %rdi, %r14
    jl      .outer_loop

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size gesummv, .-gesummv
