/* heat3d.S - AVX implementation of 3D heat equation solver */
.section .rodata
.align 32
CONST_0_125:
    .quad 0x3fc0000000000000   /* double 0.125 */

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp          /* space for n-1 and vector_limit */

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    /* Convert tsteps to half-step count */
    shlq    $1, %rdi            /* rdi = 2 * tsteps */

    /* Compute plane stride: 8 * n * n */
    movq    %rsi, %rax
    imulq   %rsi, %rax          /* n * n */
    shlq    $3, %rax            /* *8 */
    movq    %rax, %r15          /* r15 = plane stride */

    /* Compute row stride = 8 * n */
    movq    %rsi, %r10
    shlq    $3, %r10            /* r10 = 8*n (row_stride) */

    /* Store n-1 on stack (for i-loop limit and scalar k-limit) */
    movq    %rsi, %rax
    decq    %rax
    movq    %rax, (%rsp)        /* [rsp] = n-1 */

    /* Store vector loop limit (n-4) on stack */
    movq    %rsi, %rax
    subq    $4, %rax
    movq    %rax, 8(%rsp)       /* [rsp+8] = n-4 */

    /* Load constant 0.125 into ymm15 (vector) and xmm8 (scalar) */
    vbroadcastsd    CONST_0_125(%rip), %ymm15
    vmovsd          CONST_0_125(%rip), %xmm8

    /* ===== Half-step loop ===== */
.Lhalf_step_loop:
    /* i-loop: i = 1 .. n-2 */
    movq    $1, %r8             /* i counter */

.Li_loop:
    /* Compute base pointers for j=1 */
    movq    %r8, %rax
    imulq   %r15, %rax          /* rax = i * plane_stride */

    /* Source center line for j=1: rdx + i*plane_stride + row_stride */
    movq    %rdx, %rbx
    addq    %rax, %rbx
    addq    %r10, %rbx          /* rbx = center line */

    /* Destination line for j=1: rcx + i*plane_stride + row_stride */
    movq    %rcx, %r14
    addq    %rax, %r14
    addq    %r10, %r14          /* r14 = dest line */

    movq    %rbx, %rax          /* rax = center line (as per plan) */

    /* Neighbor lines in i direction */
    movq    %rax, %rbp
    addq    %r15, %rbp          /* i+1 line */
    movq    %rax, %rbx
    subq    %r15, %rbx          /* i-1 line */

    /* Neighbor lines in j direction */
    movq    %rax, %r12
    subq    %r10, %r12          /* j-1 line */
    movq    %rax, %r13
    addq    %r10, %r13          /* j+1 line */

    /* j-loop: count down from n-2 */
    movq    %rsi, %r9
    subq    $2, %r9             /* r9 = n-2 */

.Lj_loop:
    /* ===== Vectorized k-loop (4 doubles per iteration) ===== */
    movq    $1, %r11            /* k = 1 */

.Lvec_loop:
    cmpq    8(%rsp), %r11       /* compare k with n-4 */
    jge     .Lscalar_loop       /* exit if k >= n-4 */

    /* Load center and six neighbors */
    vmovupd (%rax,%r11,8), %ymm0           /* center */
    vmovupd (%rbp,%r11,8), %ymm1           /* i+1 */
    vmovupd (%rbx,%r11,8), %ymm2           /* i-1 */
    vmovupd (%r13,%r11,8), %ymm3           /* j+1 */
    vmovupd (%r12,%r11,8), %ymm4           /* j-1 */
    vmovupd 8(%rax,%r11,8), %ymm5          /* k+1 */
    vmovupd -8(%rax,%r11,8), %ymm6         /* k-1 */

    /* Compute 2*center */
    vaddpd  %ymm0, %ymm0, %ymm7

    /* d_i = (i+1) - 2c + (i-1) */
    vsubpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1

    /* d_j = (j+1) - 2c + (j-1) */
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3

    /* d_k = (k+1) - 2c + (k-1) */
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5

    /* Multiply by 0.125 */
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm5, %ymm5

    /* Sum contributions and add center */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    /* Store result */
    vmovupd %ymm1, (%r14,%r11,8)

    addq    $4, %r11
    jmp     .Lvec_loop

    /* ===== Scalar k-loop (remaining elements) ===== */
.Lscalar_loop:
    cmpq    (%rsp), %r11        /* compare k with n-1 */
    jge     .Lnext_j

    /* Load scalar values */
    vmovsd  (%rax,%r11,8), %xmm0           /* center */
    vmovsd  (%rbp,%r11,8), %xmm1           /* i+1 */
    vmovsd  (%rbx,%r11,8), %xmm2           /* i-1 */
    vmovsd  (%r13,%r11,8), %xmm3           /* j+1 */
    vmovsd  (%r12,%r11,8), %xmm4           /* j-1 */
    vmovsd  8(%rax,%r11,8), %xmm5          /* k+1 */
    vmovsd  -8(%rax,%r11,8), %xmm6         /* k-1 */

    /* 2*center */
    vaddsd  %xmm0, %xmm0, %xmm7

    /* d_i */
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1

    /* d_j */
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3

    /* d_k */
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5

    /* Multiply by 0.125 */
    vmulsd  %xmm8, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm3, %xmm3
    vmulsd  %xmm8, %xmm5, %xmm5

    /* Sum and add center */
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    /* Store */
    vmovsd  %xmm1, (%r14,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

    /* ===== Advance to next j ===== */
.Lnext_j:
    /* Increment all line pointers by row_stride */
    addq    %r10, %rax
    addq    %r10, %r14
    addq    %r10, %rbx
    addq    %r10, %rbp
    addq    %r10, %r12
    addq    %r10, %r13

    decq    %r9
    jnz     .Lj_loop

    /* ===== Next i ===== */
    incq    %r8
    cmpq    (%rsp), %r8         /* compare i with n-1 */
    jl      .Li_loop

    /* Swap source and destination arrays */
    xchgq   %rdx, %rcx

    /* Next half-step */
    decq    %rdi
    jnz     .Lhalf_step_loop

    /* Epilogue */
    addq    $16, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
