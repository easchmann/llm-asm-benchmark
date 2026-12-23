/* x86-64 assembly implementation of jacobi1d */
    .section .rodata
    .align 8
.LC0:
    .double 0.33333333333333333333   /* 1/3 */

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /* Save callee-saved registers */
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to safe registers */
    mov %rdi, %r12          /* tsteps */
    mov %rsi, %r13          /* n */
    mov %rdx, %r14          /* A */
    mov %rcx, %r15          /* B */

    /* Precompute loop bounds */
    mov %r13, %rax
    sub $5, %rax
    mov %rax, %r10          /* n - 5 */
    mov %r13, %rax
    sub $2, %rax
    mov %rax, %r11          /* n - 2 */

.outer_loop:
    test %r12, %r12
    jz  .done

    /* ============ Update B from A ============ */
    mov $1, %r8             /* i = 1 */

    /* Vector loop (4 doubles at a time) while i <= n-5 */
    cmp %r10, %r8
    jg  .scalar_b           /* if i > n-5, skip vector */

.vector_b_loop:
    lea (%r14,%r8,8), %rax  /* A + i*8 */
    lea (%r15,%r8,8), %rcx  /* B + i*8 */

    vmovupd -8(%rax), %ymm0 /* A[i-1], A[i], A[i+1], A[i+2] */
    vmovupd   (%rax), %ymm1 /* A[i],   A[i+1], A[i+2], A[i+3] */
    vmovupd  8(%rax), %ymm2 /* A[i+1], A[i+2], A[i+3], A[i+4] */

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    vbroadcastsd .LC0(%rip), %ymm3
    vmulpd %ymm3, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx)   /* store to B[i]..B[i+3] */

    add $4, %r8
    cmp %r10, %r8
    jle .vector_b_loop

.scalar_b:
    /* Scalar loop for remaining B elements */
    cmp %r11, %r8
    jg  .b_done            /* if i > n-2 */

.scalar_b_loop:
    lea (%r14,%r8,8), %rax /* A + i*8 */
    vmovsd -8(%rax), %xmm0 /* A[i-1] */
    vmovsd   (%rax), %xmm1 /* A[i] */
    vmovsd  8(%rax), %xmm2 /* A[i+1] */
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd .LC0(%rip), %xmm3
    vmulsd %xmm3, %xmm0, %xmm0

    lea (%r15,%r8,8), %rax /* B + i*8 */
    vmovsd %xmm0, (%rax)

    inc %r8
    cmp %r11, %r8
    jle .scalar_b_loop
.b_done:

    /* ============ Update A from B ============ */
    mov $1, %r8             /* i = 1 */

    /* Vector loop for A */
    cmp %r10, %r8
    jg  .scalar_a

.vector_a_loop:
    lea (%r15,%r8,8), %rax /* B + i*8 */
    lea (%r14,%r8,8), %rcx /* A + i*8 */

    vmovupd -8(%rax), %ymm0 /* B[i-1], B[i], B[i+1], B[i+2] */
    vmovupd   (%rax), %ymm1 /* B[i],   B[i+1], B[i+2], B[i+3] */
    vmovupd  8(%rax), %ymm2 /* B[i+1], B[i+2], B[i+3], B[i+4] */

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    vbroadcastsd .LC0(%rip), %ymm3
    vmulpd %ymm3, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx)   /* store to A[i]..A[i+3] */

    add $4, %r8
    cmp %r10, %r8
    jle .vector_a_loop

.scalar_a:
    /* Scalar loop for remaining A elements */
    cmp %r11, %r8
    jg  .a_done

.scalar_a_loop:
    lea (%r15,%r8,8), %rax /* B + i*8 */
    vmovsd -8(%rax), %xmm0 /* B[i-1] */
    vmovsd   (%rax), %xmm1 /* B[i] */
    vmovsd  8(%rax), %xmm2 /* B[i+1] */
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd .LC0(%rip), %xmm3
    vmulsd %xmm3, %xmm0, %xmm0

    lea (%r14,%r8,8), %rax /* A + i*8 */
    vmovsd %xmm0, (%rax)

    inc %r8
    cmp %r11, %r8
    jle .scalar_a_loop
.a_done:

    dec %r12
    jmp .outer_loop

.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    .size jacobi1d, .-jacobi1d
