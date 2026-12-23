.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Save callee-saved register rbx */
    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    /* Register assignment:
       r10 = n
       r11 = n*8 (row stride in bytes)
       rax = x_base
       rdi = outer loop counter (rows remaining)
       rsi = A_row pointer
       rdx = B_row pointer
       rcx = tmp pointer (output)
       r8  = x pointer (reset each row)
       r9  = y pointer (output)
       rbx = inner loop chunk counter / remainder counter
    */

    /* Copy arguments to working registers */
    movq %rdi, %r10          /* r10 = n */
    movq %r8, %rax           /* rax = x_base */
    leaq (%r10,%r10,8), %r11 /* r11 = n*8 (since 8*8=64? wait: n*8 bytes. leaq (%r10,%r10,8) = r10 + 8*r10 = 9*r10. That's wrong. */
    /* Correct: r11 = n * 8. Use leaq (%r10,%r10,4), %r11? No, scale 8 not allowed. Use shl or imul. */
    /* Better: leaq 0(,%r10,8), %r11 */
    leaq 0(,%r10,8), %r11    /* r11 = n*8 */
    movq %r10, %rdi          /* rdi = outer counter = n */

    /* rsi, rdx, rcx, r9 already hold A, B, tmp, y */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd %xmm0, %ymm0   /* alpha */
    vbroadcastsd %xmm1, %ymm1   /* beta */

    /* Outer loop over rows */
    .p2align 4
.outer_loop:
    testq %rdi, %rdi
    jz .outer_done

    /* Reset x pointer to base for this row */
    movq %rax, %r8

    /* Initialize vector accumulators */
    vxorpd %ymm2, %ymm2, %ymm2   /* accA */
    vxorpd %ymm3, %ymm3, %ymm3   /* accB */
    /* Initialize scalar remainder accumulators */
    vxorpd %xmm7, %xmm7, %xmm7   /* remA */
    vxorpd %xmm8, %xmm8, %xmm8   /* remB */

    /* Compute number of 4-double chunks */
    movq %r10, %rbx
    shrq $2, %rbx                /* rbx = n/4 */

    /* Vectorized inner loop (4 doubles per iteration) */
    .p2align 4
.inner_loop:
    testq %rbx, %rbx
    jz .inner_remainder

    vmovupd (%r8), %ymm4         /* load 4 x */
    vmovupd (%rsi), %ymm5        /* load 4 A */
    vmovupd (%rdx), %ymm6        /* load 4 B */

    vfmadd231pd %ymm4, %ymm5, %ymm2   /* accA += x * A */
    vfmadd231pd %ymm4, %ymm6, %ymm3   /* accB += x * B */

    addq $32, %r8                /* advance x by 4 doubles */
    addq $32, %rsi               /* advance A_row */
    addq $32, %rdx               /* advance B_row */

    decq %rbx
    jnz .inner_loop

    /* Handle remainder elements (n % 4) */
.inner_remainder:
    movq %r10, %rbx
    andq $3, %rbx                /* rbx = n % 4 */
    jz .horizontal_sum

.rem_loop:
    testq %rbx, %rbx
    jz .horizontal_sum

    vmovsd (%r8), %xmm9          /* load x */
    vmovsd (%rsi), %xmm10        /* load A */
    vmovsd (%rdx), %xmm11        /* load B */

    vfmadd231sd %xmm9, %xmm10, %xmm7   /* remA += x * A */
    vfmadd231sd %xmm9, %xmm11, %xmm8   /* remB += x * B */

    addq $8, %r8
    addq $8, %rsi
    addq $8, %rdx

    decq %rbx
    jnz .rem_loop

    /* Horizontal sum of vector accumulators */
.horizontal_sum:
    /* Sum ymm2 (accA) */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    /* Sum ymm3 (accB) */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    /* Add scalar remainder */
    vaddsd %xmm7, %xmm2, %xmm2   /* xmm2 = tmp[i] */
    vaddsd %xmm8, %xmm3, %xmm3   /* xmm3 = B[i] dot x */

    /* Store tmp[i] */
    vmovsd %xmm2, (%rcx)

    /* Compute y[i] = alpha * tmp[i] + beta * (B[i] dot x) */
    vmulsd %xmm0, %xmm2, %xmm2   /* alpha * tmp[i] */
    vmulsd %xmm1, %xmm3, %xmm3   /* beta * Bdotx */
    vaddsd %xmm3, %xmm2, %xmm2   /* y[i] */
    vmovsd %xmm2, (%r9)

    /* Advance to next row */
    addq %r11, %rsi              /* A_row += n*8 */
    addq %r11, %rdx              /* B_row += n*8 */
    addq $8, %rcx                /* tmp += 8 */
    addq $8, %r9                 /* y += 8 */

    decq %rdi
    jnz .outer_loop

.outer_done:
    /* Restore rbx and return */
    popq %rbx
    .cfi_def_cfa_offset 8
    ret

.size gesummv, .-gesummv
