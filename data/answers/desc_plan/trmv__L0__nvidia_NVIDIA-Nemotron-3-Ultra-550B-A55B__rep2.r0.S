.text
.globl trmv
.type trmv, @function
trmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* L base */
    movq    %rdx, %r14        /* x base */
    movq    %rcx, %r15        /* y base */

    /* Compute stride = n * 8 (bytes per row) */
    leaq    (%r12,%r12,4), %r8    /* r8 = n*5 */
    leaq    (%r8,%r12,2), %r8     /* r8 = n*5 + n*2 = n*7? Wait, better: n*8 */
    /* Actually simpler: shift left by 3 (multiply by 8) */
    movq    %r12, %r8
    shlq    $3, %r8               /* r8 = n * 8 */

    /* Initialize outer loop index i = 0 */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r13, %rsi            /* row pointer = L */

outer_loop:
    /* Check if i >= n */
    cmpq    %r12, %rbx
    jge     done

    /* Set up pointers for current row */
    movq    %r14, %r10            /* r10 = x base */
    movq    %rsi, %r11            /* r11 = current row base */

    /* total_elements = i + 1 */
    movq    %rbx, %r9
    incq    %r9                   /* r9 = i + 1 */

    /* vector_count = (i+1) / 4 */
    movq    %r9, %rcx
    shrq    $2, %rcx              /* rcx = (i+1) >> 2 */

    /* remainder = (i+1) & 3 */
    andq    $3, %r9               /* r9 = (i+1) & 3 */

    /* Zero accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0   /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3   /* scalar accumulator */

    /* Vector inner loop */
    testq   %rcx, %rcx
    jz      scalar_loop

vector_loop:
    vmovupd (%r11), %ymm1         /* load 4 doubles from L */
    vmovupd (%r10), %ymm2         /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm1, %ymm1   /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    addq    $32, %r11             /* advance L pointer by 4*8 bytes */
    addq    $32, %r10             /* advance x pointer by 4*8 bytes */
    decq    %rcx
    jnz     vector_loop

scalar_loop:
    testq   %r9, %r9
    jz      hsum

    vmovsd  (%r11), %xmm4         /* load L element */
    vmovsd  (%r10), %xmm5         /* load x element */
    vmulsd  %xmm5, %xmm4, %xmm4   /* multiply */
    vaddsd  %xmm4, %xmm3, %xmm3   /* accumulate scalar */
    addq    $8, %r11
    addq    $8, %r10
    decq    %r9
    jnz     scalar_loop

hsum:
    /* Horizontal reduction of ymm0 */
    vextractf128 $1, %ymm0, %xmm1 /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0   /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0   /* horizontal add -> sum in low 64 bits */
    vaddsd  %xmm3, %xmm0, %xmm0   /* add scalar remainder */

    /* Store result to y[i] */
    vmovsd  %xmm0, (%r15,%rbx,8)

    /* Advance outer loop */
    incq    %rbx
    addq    %r8, %rsi             /* row pointer += stride */
    jmp     outer_loop

done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
