/* atax.S - x86-64 assembly for atax */
    .text
    .globl atax
    .type atax, @function

atax:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments */
    movq %rdi, %r12   /* m */
    movq %rsi, %r13   /* n */
    movq %rdx, %r14   /* A */
    movq %rcx, %r15   /* x */
    movq %r8, %rbx    /* y */
    movq %r9, %rbp    /* tmp */

    /* Step 1: tmp = A * x */
    movq %r14, %rsi   /* rsi = &A[0] */
    movq %rbp, %rdi   /* rdi = &tmp[0] */
    movq %r12, %r11   /* r11 = m (row counter) */

.L1_row_loop:
    testq %r11, %r11
    jz   .L1_row_done

    /* Dot product for current row, using unaligned SIMD */
    vxorpd %ymm0, %ymm0, %ymm0   /* vector accumulator */
    vxorpd %xmm4, %xmm4, %xmm4   /* scalar accumulator for remainder */

    /* Split n into vector part and remainder */
    movq %r13, %rdx
    movq %rdx, %r9
    shrq $2, %rdx          /* rdx = n / 4 */
    andq $3, %r9           /* r9  = n % 4 */

    /* Vector loop: process 4 doubles at a time */
    xorq %rcx, %rcx
    movq %r15, %r8         /* r8 = &x[0] */
.L1_vec_loop:
    cmpq %rdx, %rcx
    jge  .L1_vec_done
    vmovupd (%rsi), %ymm1   /* A[i*n + 4*rcx .. +3] */
    vmovupd (%r8), %ymm2    /* x[4*rcx .. +3] */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %r8
    incq %rcx
    jmp  .L1_vec_loop
.L1_vec_done:

    /* Scalar remainder loop */
    xorq %rcx, %rcx
.L1_scalar_loop:
    cmpq %r9, %rcx
    jge  .L1_scalar_done
    vmovsd (%rsi), %xmm1   /* A[i*n + vec*4 + rcx] */
    vmovsd (%r8), %xmm2    /* x[vec*4 + rcx] */
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    addq $8, %rsi
    addq $8, %r8
    incq %rcx
    jmp  .L1_scalar_loop
.L1_scalar_done:

    /* Reduce vector accumulator to a single double */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0

    /* Store tmp[i] */
    vmovsd %xmm0, (%rdi)

    /* Advance pointers: rsi already points to next row, rdi to next tmp */
    addq $8, %rdi
    decq %r11
    jmp  .L1_row_loop
.L1_row_done:

    /* Step 2: y = A^T * tmp */
    /* First zero y */
    movq %rbx, %rdi
    movq %r13, %rdx
    movq %rdx, %r9
    shrq $2, %rdx
    andq $3, %r9

    xorq %rcx, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
.L2_zero_vec:
    cmpq %rdx, %rcx
    jge  .L2_zero_vec_done
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    incq %rcx
    jmp  .L2_zero_vec
.L2_zero_vec_done:

    xorq %rcx, %rcx
    vxorpd %xmm0, %xmm0, %xmm0
.L2_zero_scalar:
    cmpq %r9, %rcx
    jge  .L2_zero_scalar_done
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    incq %rcx
    jmp  .L2_zero_scalar
.L2_zero_scalar_done:

    /* Accumulate rows */
    movq %r14, %rsi   /* rsi = &A[0] */
    movq %rbp, %rdi   /* rdi = &tmp[0] */
    movq %r12, %r11   /* r11 = m (row counter) */

.L2_row_loop:
    testq %r11, %r11
    jz   .L2_row_done

    /* Load tmp[i] and broadcast to vector register */
    vmovsd (%rdi), %xmm5
    vbroadcastsd %xmm5, %ymm5   /* all lanes = tmp[i] */

    /* Split n again */
    movq %r13, %rdx
    movq %rdx, %r9
    shrq $2, %rdx
    andq $3, %r9

    /* Vector accumulate for this row */
    movq %rbx, %r8             /* r8 = &y[0] */
    xorq %rcx, %rcx
.L2_vec_loop:
    cmpq %rdx, %rcx
    jge  .L2_vec_done
    vmovupd (%rsi), %ymm1      /* A[i*n + 4*rcx + ..] */
    vmovupd (%r8), %ymm2       /* y[4*rcx + ..] */
    vmulpd  %ymm5, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq $32, %rsi
    addq $32, %r8
    incq %rcx
    jmp  .L2_vec_loop
.L2_vec_done:

    /* Scalar remainder for this row */
    xorq %rcx, %rcx
.L2_scalar_loop:
    cmpq %r9, %rcx
    jge  .L2_scalar_done
    vmovsd (%rsi), %xmm1       /* A[i*n + vec*4 + rcx] */
    vmovsd (%r8), %xmm2        /* y[vec*4 + rcx] */
    vmulsd %xmm5, %xmm1, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r8)
    addq $8, %rsi
    addq $8, %r8
    incq %rcx
    jmp  .L2_scalar_loop
.L2_scalar_done:

    /* rsi already points to next row; advance tmp pointer */
    addq $8, %rdi
    decq %r11
    jmp  .L2_row_loop
.L2_row_done:

    /* Suppress AVX‑SSE transition penalty */
    vzeroupper

    /* Restore callee‑saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
