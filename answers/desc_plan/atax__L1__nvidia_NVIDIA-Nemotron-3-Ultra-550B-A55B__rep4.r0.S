.section .text
.globl atax
.type atax, @function
atax:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* x */
    movq    %r8,  %rbx          /* y (base) */
    movq    %r9,  %rbp          /* tmp (base) */

    /* Zero y array (length n) */
    vxorpd  %ymm0, %ymm0, %ymm0         /* ymm0 = 0 */
    movq    %rbx, %r8                   /* r8 = y pointer */
    movq    %r13, %rcx                  /* rcx = n */
    shrq    $2, %rcx                    /* rcx = n/4 */
    testq   %rcx, %rcx
    jz      1f
.zero_y_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rcx
    jnz     .zero_y_vec
1:
    movq    %r13, %rcx
    andq    $3, %rcx                    /* rcx = n%4 */
    testq   %rcx, %rcx
    jz      2f
.zero_y_scalar:
    vmovq   %xmm0, (%r8)
    addq    $8, %r8
    decq    %rcx
    jnz     .zero_y_scalar
2:

    /* Precompute row stride = n * 8 */
    movq    %r13, %r8
    shlq    $3, %r8                     /* r8 = row_stride in bytes */

    /* Initialize outer loop pointers */
    movq    %r14, %r10                  /* r10 = current row start (A + i*n) */
    movq    %rbp, %r11                  /* r11 = current tmp slot */

.outer_loop:
    /* --- Dot product: tmp[i] = A[i,:] · x --- */
    movq    %r10, %rax                  /* rax = row traversal pointer */
    movq    %r15, %rsi                  /* rsi = x traversal pointer */
    vxorpd  %ymm1, %ymm1, %ymm1         /* ymm1 = accumulator */
    movq    %r13, %rcx
    shrq    $2, %rcx                    /* rcx = n/4 */
    testq   %rcx, %rcx
    jz      3f
.dot_vec:
    vmovupd (%rax), %ymm2               /* load 4 doubles from A row */
    vmovupd (%rsi), %ymm3               /* load 4 doubles from x */
    vmulpd  %ymm3, %ymm2, %ymm2         /* ymm2 = A * x */
    vaddpd  %ymm2, %ymm1, %ymm1         /* accumulate */
    addq    $32, %rax
    addq    $32, %rsi
    decq    %rcx
    jnz     .dot_vec
3:
    /* Horizontal sum of ymm1 -> xmm1 */
    vextractf128 $1, %ymm1, %xmm2       /* high 128 bits */
    vaddpd  %xmm2, %xmm1, %xmm1         /* add high to low */
    vhaddpd %xmm1, %xmm1, %xmm1         /* horizontal add: xmm1[0] = total sum */

    /* Scalar remainder for dot product */
    movq    %r13, %rcx
    andq    $3, %rcx                    /* rcx = n%4 */
    testq   %rcx, %rcx
    jz      4f
.dot_scalar:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %rax
    addq    $8, %rsi
    decq    %rcx
    jnz     .dot_scalar
4:
    /* Store tmp[i] */
    vmovsd  %xmm1, (%r11)
    addq    $8, %r11

    /* --- Update y: y[:] += A[i,:] * tmp[i] --- */
    vbroadcastsd %xmm1, %ymm0           /* broadcast tmp[i] to all 4 lanes */
    movq    %rbx, %rdi                  /* rdi = y traversal pointer */
    movq    %r10, %rax                  /* rax = row traversal pointer (reset) */
    movq    %r13, %rcx
    shrq    $2, %rcx                    /* rcx = n/4 */
    testq   %rcx, %rcx
    jz      5f
.update_y_vec:
    vmovupd (%rdi), %ymm1               /* load y chunk */
    vmovupd (%rax), %ymm2               /* load A row chunk */
    vmulpd  %ymm0, %ymm2, %ymm2         /* scale by tmp[i] */
    vaddpd  %ymm2, %ymm1, %ymm1         /* y += A * tmp[i] */
    vmovupd %ymm1, (%rdi)               /* store back */
    addq    $32, %rdi
    addq    $32, %rax
    decq    %rcx
    jnz     .update_y_vec
5:
    /* Scalar remainder for y update */
    movq    %r13, %rcx
    andq    $3, %rcx                    /* rcx = n%4 */
    testq   %rcx, %rcx
    jz      6f
.update_y_scalar:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2         /* xmm0 low 64 = tmp[i] */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rdi
    addq    $8, %rax
    decq    %rcx
    jnz     .update_y_scalar
6:

    /* Advance to next row */
    addq    %r8, %r10                   /* r10 += row_stride */
    decq    %r12                        /* m-- */
    jnz     .outer_loop

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
