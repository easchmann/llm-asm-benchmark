    .text
    .globl atax
    .type atax, @function

atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    /* Save arguments into callee-saved registers */
    movq %rdi, %rbx          /* m */
    movq %rsi, %r12          /* n */
    movq %rdx, %r13          /* A */
    movq %rcx, %r14          /* x */
    movq %r8,  %r15          /* y */
    movq %r9,  %rbp          /* tmp */

    /* If m == 0 or n == 0 (never happens per spec, but safe) */
    testq %rbx, %rbx
    jz   .L_done
    testq %r12, %r12
    jz   .L_done

    /* ------------------------------------------------------------
       Part 1: tmp = A * x   (size m)
       For i = 0 .. m-1:
           tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
       ------------------------------------------------------------ */
    xorq %r10, %r10                 /* i = 0 */
.L_row_loop:
    cmpq %rbx, %r10
    jge  .L_row_done

    /* row_base = A + i*n  */
    movq %r10, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %r9         /* r9 = &A[i][0] */

    /* vector part: process j = 0 .. n-4 step 4 */
    vxorpd %ymm0, %ymm0, %ymm0      /* accumulator = 0 */
    xorq %r11, %r11                 /* j = 0 */
    movq %r12, %rcx                 /* copy n for loop bound */
    subq $4, %rcx
    js   .L_scalar_tail1            /* if n<4 skip vector loop */

.L_vec_loop1:
    cmpq %rcx, %r11
    jg   .L_scalar_tail1
    vmovupd (%r9,%r11,8), %ymm1     /* A[i][j..j+3] */
    vmovupd (%r14,%r11,8), %ymm2    /* x[j..j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq $4, %r11
    jmp  .L_vec_loop1

.L_scalar_tail1:
    /* scalar tail for remaining 0..3 elements */
.L_scalar_loop1:
    cmpq %r12, %r11
    jge  .L_store_tmp
    movsd (%r9,%r11,8), %xmm1
    movsd (%r14,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    jmp  .L_scalar_loop1

.L_store_tmp:
    /* horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%r10,8)     /* tmp[i] = sum */

    incq %r10
    jmp  .L_row_loop
.L_row_done:

    /* ------------------------------------------------------------
       Part 2: y = A^T * tmp   (size n)
       For j = 0 .. n-1:
           y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]
       ------------------------------------------------------------ */
    xorq %r11, %r11                 /* j = 0 */
.L_col_loop:
    cmpq %r12, %r11
    jge  .L_col_done

    /* scalar accumulation over i = 0 .. m-1 */
    vzeroupper                      /* clear upper YMM state before using xmm */
    xorpd %xmm0, %xmm0              /* accumulator = 0 */
    xorq %r10, %r10                 /* i = 0 */

.L_scalar_col_loop:
    cmpq %rbx, %r10
    jge  .L_store_y

    /* compute A[i*n + j] address */
    movq %r10, %rax
    imulq %r12, %rax
    addq %r11, %rax
    movsd (%r13,%rax,8), %xmm1      /* A[i][j] */
    movsd (%rbp,%r10,8), %xmm2      /* tmp[i] */
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %r10
    jmp  .L_scalar_col_loop

.L_store_y:
    movsd %xmm0, (%r15,%r11,8)      /* y[j] = sum */
    incq %r11
    jmp  .L_col_loop

.L_col_done:
    vzeroupper

.L_done:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size atax, .-atax
