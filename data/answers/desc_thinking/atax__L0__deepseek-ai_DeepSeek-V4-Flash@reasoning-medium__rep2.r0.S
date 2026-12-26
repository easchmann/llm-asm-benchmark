/* atax implementation in x86-64 AT&T syntax */

.text
.globl atax
.type atax, @function
atax:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments into callee-saved registers */
    movq %rdi, %r12          /* m */
    movq %rsi, %r13          /* n */
    movq %rdx, %r14          /* A */
    movq %rcx, %r15          /* x */
    movq %r8, %rbx           /* y */
    movq %r9, %rbp           /* tmp */

    /* row stride = n * 8  (bytes to advance between rows) */
    movq %r13, %r11
    shlq $3, %r11

    /* Zero y[0..n-1] */
    movq %rbx, %rsi          /* y_ptr = y */
    movq %r13, %rcx
    shrq $2, %rcx            /* vec_count = n/4 */
    vxorpd %ymm0, %ymm0, %ymm0
    je  .L_zero_rem_start
.L_zero_vec:
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    decq %rcx
    jnz .L_zero_vec
.L_zero_rem_start:
    movq %r13, %rcx
    andq $3, %rcx            /* rem = n%4 */
    jz  .L_zero_done
.L_zero_rem:
    vmovsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz .L_zero_rem
.L_zero_done:

    /* Main loop over i = 0 .. m-1 */
    xorl %ecx, %ecx          /* i = 0 */
    movq %r14, %rsi          /* row_start = A */

.L_i_loop:
    cmpq %r12, %rcx
    jge .L_i_end

    /* ---- Compute tmp[i] = dot(row_start, x) ---- */
    movq %r15, %rdi          /* x_ptr = x */
    movq %rsi, %r9           /* row_ptr = row_start */
    vxorpd %ymm0, %ymm0, %ymm0   /* vector accumulator = 0 */
    vxorpd %xmm4, %xmm4, %xmm4   /* scalar remainder accumulator = 0 */

    /* vector part (4 doubles at a time) */
    movq %r13, %r8
    shrq $2, %r8
    jz  .L_dot_rem_init
.L_dot_vec:
    vmovupd (%rdi), %ymm1
    vmovupd (%r9), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3   /* ymm3 = row * x */
    vaddpd %ymm3, %ymm0, %ymm0
    addq $32, %rdi
    addq $32, %r9
    decq %r8
    jnz .L_dot_vec

    /* scalar remainder */
.L_dot_rem_init:
    movq %r13, %r8
    andq $3, %r8
    jz  .L_dot_reduce
.L_dot_rem:
    vmovsd (%rdi), %xmm1
    vmovsd (%r9), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3   /* xmm3 = row * x */
    vaddsd %xmm3, %xmm4, %xmm4
    addq $8, %rdi
    addq $8, %r9
    decq %r8
    jnz .L_dot_rem

.L_dot_reduce:
    /* reduce ymm0 to scalar */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* low+high */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal sum */
    vaddsd  %xmm4, %xmm0, %xmm0     /* add remainder */
    vmovsd  %xmm0, (%rbp)           /* tmp[i] = t */
    vbroadcastsd %xmm0, %ymm5       /* ymm5 = [t,t,t,t] */

    /* ---- Update y[j] += row_start[j] * t ---- */
    movq %rsi, %r9           /* row_ptr = row_start */
    movq %rbx, %r10          /* y_ptr = y */

    /* vector part */
    movq %r13, %r8
    shrq $2, %r8
    jz  .L_y_rem_init
.L_y_vec:
    vmovupd (%r9), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm2   /* ymm2 = row*t */
    vmovupd (%r10), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10)
    addq $32, %r9
    addq $32, %r10
    decq %r8
    jnz .L_y_vec

.L_y_rem_init:
    /* scalar remainder */
    movq %r13, %r8
    andq $3, %r8
    jz  .L_y_done
.L_y_rem:
    vmovsd (%r9), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm2
    vmovsd (%r10), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r10)
    addq $8, %r9
    addq $8, %r10
    decq %r8
    jnz .L_y_rem

.L_y_done:
    /* advance row_start by row_stride */
    addq %r11, %rsi
    /* advance tmp pointer */
    addq $8, %rbp
    /* increment i */
    incq %rcx
    jmp .L_i_loop

.L_i_end:
    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size atax, .-atax
