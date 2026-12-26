    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* Constant 1/3 stored in .rodata */
.section .rodata
.align 8
.LC0:
    .double 0.3333333333333333

.text
.align 16
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp

    /* Save arguments and compute derived values */
    movq    %rdi, %r8          /* tsteps */
    movq    %rsi, %r9          /* n */
    leaq    -2(%r9), %r10      /* n-2 (last interior index) */
    leaq    -5(%r9), %r11      /* n-5 (for vector loop condition) */

    /* Load 1/3 constants */
    movsd   .LC0(%rip), %xmm0   /* scalar 1/3 */
    vbroadcastsd %xmm0, %ymm1   /* vector 1/3 */

.L_loop_tsteps:
    /* ===== First pass: B[i] = (A[i-1] + A[i] + A[i+1])/3 ===== */
    movq    $1, %rax            /* i = 1 */
    cmpq    %r11, %rax
    jg      .L_scalar_first_pass

.L_vector_first_pass:
    vmovupd -8(%rdx, %rax, 8), %ymm2   /* A[i-1..i+2] */
    vmovupd (%rdx, %rax, 8), %ymm3     /* A[i..i+3]   */
    vmovupd 8(%rdx, %rax, 8), %ymm4    /* A[i+1..i+4] */
    vaddpd  %ymm3, %ymm2, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %rax, 8)     /* B[i..i+3]   */
    addq    $4, %rax
    cmpq    %r11, %rax
    jle     .L_vector_first_pass

.L_scalar_first_pass:
    cmpq    %r10, %rax
    jg      .L_second_pass
.L_scalar_first_loop:
    movq    %rax, %rdi
    decq    %rdi                    /* i-1 */
    movq    %rax, %rsi
    incq    %rsi                    /* i+1 */
    movsd   (%rdx, %rdi, 8), %xmm5  /* A[i-1] */
    movsd   (%rdx, %rax, 8), %xmm6  /* A[i]   */
    addsd   %xmm6, %xmm5
    movsd   (%rdx, %rsi, 8), %xmm6  /* A[i+1] */
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm5, (%rcx, %rax, 8)  /* B[i]   */
    incq    %rax
    cmpq    %r10, %rax
    jle     .L_scalar_first_loop

.L_second_pass:
    /* ===== Second pass: A[i] = (B[i-1] + B[i] + B[i+1])/3 ===== */
    movq    $1, %rax
    cmpq    %r11, %rax
    jg      .L_scalar_second_pass

.L_vector_second_pass:
    vmovupd -8(%rcx, %rax, 8), %ymm2   /* B[i-1..i+2] */
    vmovupd (%rcx, %rax, 8), %ymm3     /* B[i..i+3]   */
    vmovupd 8(%rcx, %rax, 8), %ymm4    /* B[i+1..i+4] */
    vaddpd  %ymm3, %ymm2, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx, %rax, 8)     /* A[i..i+3]   */
    addq    $4, %rax
    cmpq    %r11, %rax
    jle     .L_vector_second_pass

.L_scalar_second_pass:
    cmpq    %r10, %rax
    jg      .L_next_tstep
.L_scalar_second_loop:
    movq    %rax, %rdi
    decq    %rdi                    /* i-1 */
    movq    %rax, %rsi
    incq    %rsi                    /* i+1 */
    movsd   (%rcx, %rdi, 8), %xmm5  /* B[i-1] */
    movsd   (%rcx, %rax, 8), %xmm6  /* B[i]   */
    addsd   %xmm6, %xmm5
    movsd   (%rcx, %rsi, 8), %xmm6  /* B[i+1] */
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm5, (%rdx, %rax, 8)  /* A[i]   */
    incq    %rax
    cmpq    %r10, %rax
    jle     .L_scalar_second_loop

.L_next_tstep:
    decq    %r8
    jnz     .L_loop_tsteps

    vzeroupper
    leave
    ret
.size jacobi1d, .-jacobi1d
