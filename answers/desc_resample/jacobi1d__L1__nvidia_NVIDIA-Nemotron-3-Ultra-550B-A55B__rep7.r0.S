.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Save callee-saved registers (including one extra for 16-byte stack alignment) */
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to non-volatile registers */
    movq %rdi, %r8          /* tsteps */
    movq %rsi, %r9          /* n */
    movq %rdx, %r10         /* A (base) */
    movq %rcx, %r11         /* B (base) */

    /* Load constant 1/3 into ymm0 (broadcast) */
    vmovsd one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Compute loop bounds: n-2, vector_count = (n-2)/4, remainder = (n-2)%4 */
    movq %r9, %rax
    subq $2, %rax
    movq %rax, %r12         /* r12 = n-2 (total inner iterations) */
    movq %rax, %r13
    shrq $2, %r13           /* r13 = vector_count */
    andq $3, %rax
    movq %rax, %r14         /* r14 = remainder */

    /* Outer loop over tsteps */
.Louter_loop:
    /* ---------- Update B from A ---------- */
    /* Pointers for vector loop: 
       rcx = A[i-1], rdx = A[i], rdi = A[i+1], rsi = B[i] */
    movq %r10, %rcx
    leaq 8(%rcx), %rdx
    leaq 16(%rcx), %rdi
    movq %r11, %rsi
    leaq 8(%rsi), %rsi
    movq %r13, %rax         /* vector counter */
    testq %rax, %rax
    jz .LB_scalar

.LB_vec_loop:
    vmovupd (%rcx), %ymm1           /* A[i-1 .. i+2] */
    vmovupd (%rdx), %ymm2           /* A[i   .. i+3] */
    vmovupd (%rdi), %ymm3           /* A[i+1 .. i+4] */
    vaddpd %ymm2, %ymm1, %ymm1      /* ymm1 = A[i-1]+A[i] */
    vaddpd %ymm3, %ymm1, %ymm1      /* ymm1 = A[i-1]+A[i]+A[i+1] */
    vmulpd %ymm0, %ymm1, %ymm1      /* ymm1 = (sum)/3 */
    vmovupd %ymm1, (%rsi)           /* store to B[i..i+3] */
    addq $32, %rcx
    addq $32, %rdx
    addq $32, %rdi
    addq $32, %rsi
    decq %rax
    jnz .LB_vec_loop

.LB_scalar:
    movq %r14, %rax         /* remainder counter */
    testq %rax, %rax
    jz .LB_done
.LB_scalar_loop:
    vmovsd (%rcx), %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rcx
    addq $8, %rdx
    addq $8, %rdi
    addq $8, %rsi
    decq %rax
    jnz .LB_scalar_loop
.LB_done:

    /* ---------- Update A from B ---------- */
    /* Pointers: 
       rcx = B[i-1], rdx = B[i], rdi = B[i+1], rsi = A[i] */
    movq %r11, %rcx
    leaq 8(%rcx), %rdx
    leaq 16(%rcx), %rdi
    movq %r10, %rsi
    leaq 8(%rsi), %rsi
    movq %r13, %rax         /* vector counter */
    testq %rax, %rax
    jz .LA_scalar

.LA_vec_loop:
    vmovupd (%rcx), %ymm1
    vmovupd (%rdx), %ymm2
    vmovupd (%rdi), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rcx
    addq $32, %rdx
    addq $32, %rdi
    addq $32, %rsi
    decq %rax
    jnz .LA_vec_loop

.LA_scalar:
    movq %r14, %rax
    testq %rax, %rax
    jz .LA_done
.LA_scalar_loop:
    vmovsd (%rcx), %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rcx
    addq $8, %rdx
    addq $8, %rdi
    addq $8, %rsi
    decq %rax
    jnz .LA_scalar_loop
.LA_done:

    /* Next tstep */
    decq %r8
    jnz .Louter_loop

    /* Clean up and return */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
one_third:
    .double 0.33333333333333331483   /* 1.0/3.0 as double */
