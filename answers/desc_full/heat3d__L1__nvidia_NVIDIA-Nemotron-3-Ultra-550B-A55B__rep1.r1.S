/* 3D heat diffusion stencil, x86-64 AVX2 implementation */
.section .rodata
.align 32
.LC0: .double 0.125          /* 1/8 */
.LC1: .double 0.25           /* 1/4 */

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

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %rbx            /* tsteps */
    movq    %rsi, %r10            /* n */
    movq    %rdx, %r12            /* A (preserved) */
    movq    %rcx, %r13            /* B (preserved) */

    /* Compute loop limits and strides */
    movq    %r10, %r11
    subq    $2, %r11              /* r11 = limit_i = limit_j = n-2 */

    /* stride_j = n * 8 (bytes) */
    movq    %r10, %r8
    salq    $3, %r8               /* r8 = n*8 */

    /* stride_i = n*n * 8 */
    movq    %r10, %r9
    imulq   %r10, %r9             /* r9 = n*n */
    salq    $3, %r9               /* r9 = n*n*8 */

    /* limit_k_vec = (n-2) & ~3 (multiple of 4) */
    movq    %r11, %rdi
    andq    $-4, %rdi             /* rdi = limit_k_vec */

    /* Load constants into vector registers */
    vmovsd  .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = 0.125 */
    vmovsd  .LC1(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = 0.25 */

    /* Main time-step loop */
    testq   %rbx, %rbx
    jle     .Lend_tsteps
.Ltstep_loop:
    /* Two half-steps per time step: first B from A, then A from B */
    movq    %r12, %r14            /* in = A */
    movq    %r13, %r15            /* out = B */
    movq    $2, %rbp              /* half-step counter */
.Lhalf_loop:
    /* Loop over i = 1 .. n-2 */
    movq    $1, %rcx              /* i = 1 */
.Li_loop:
    /* Loop over j = 1 .. n-2 */
    movq    $1, %rdx              /* j = 1 */
.Lj_loop:
    /* Compute base byte offset for (i,j,1): i*stride_i + j*stride_j + 8 */
    movq    %rcx, %rax
    imulq   %r9, %rax             /* i * stride_i */
    movq    %rdx, %rsi
    imulq   %r8, %rsi             /* j * stride_j */
    addq    %rsi, %rax
    addq    $8, %rax              /* +8 for k=1 */
    movq    %rax, %rsi            /* rsi = current k byte offset */

    /* Vectorized k loop (step 4) */
    testq   %rdi, %rdi
    jle     .Lvec_done
    movq    %rdi, %r10
    sarq    $2, %r10              /* r10 = vector iteration count = limit_k_vec/4 */
.Lvec_loop:
    /* Load 7 vectors from input array (%r14) */
    vmovupd (%r14,%rsi), %ymm2            /* center */
    movq    %rsi, %rax
    subq    $8, %rax
    vmovupd (%r14,%rax), %ymm3            /* left (k-1) */
    movq    %rsi, %rax
    addq    $8, %rax                      /* FIXED: was +32, now +8 for k+1 */
    vmovupd (%r14,%rax), %ymm4            /* right (k+1) */
    movq    %rsi, %rax
    subq    %r8, %rax
    vmovupd (%r14,%rax), %ymm5            /* up (j-1) */
    movq    %rsi, %rax
    addq    %r8, %rax
    vmovupd (%r14,%rax), %ymm6            /* down (j+1) */
    movq    %rsi, %rax
    subq    %r9, %rax
    vmovupd (%r14,%rax), %ymm7            /* front (i-1) */
    movq    %rsi, %rax
    addq    %r9, %rax
    vmovupd (%r14,%rax), %ymm8            /* back (i+1) */

    /* sum_neighbors = left + right + up + down + front + back */
    vaddpd  %ymm3, %ymm4, %ymm9
    vaddpd  %ymm5, %ymm6, %ymm10
    vaddpd  %ymm7, %ymm8, %ymm11
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm9, %ymm11, %ymm9

    /* sum_neighbors *= 0.125 */
    vmulpd  %ymm0, %ymm9, %ymm9

    /* center * 0.25 */
    vmulpd  %ymm1, %ymm2, %ymm10

    /* result = center*0.25 + sum_neighbors*0.125 */
    vaddpd  %ymm9, %ymm10, %ymm9

    /* Store result to output array (%r15) */
    vmovupd %ymm9, (%r15,%rsi)

    /* Next vector */
    addq    $32, %rsi
    decq    %r10
    jne     .Lvec_loop

.Lvec_done:
    /* Scalar remainder loop for k = limit_k_vec+1 .. n-2 */
    movq    %r11, %r10
    subq    %rdi, %r10              /* r10 = remainder count */
    testq   %r10, %r10
    jle     .Lj_next
.Lscalar_loop:
    /* Load scalar values from input */
    vmovsd  (%r14,%rsi), %xmm2          /* center */
    vmovsd  -8(%r14,%rsi), %xmm3        /* left */
    vmovsd  8(%r14,%rsi), %xmm4         /* right */
    movq    %rsi, %rax
    subq    %r8, %rax
    vmovsd  (%r14,%rax), %xmm5          /* up */
    movq    %rsi, %rax
    addq    %r8, %rax
    vmovsd  (%r14,%rax), %xmm6          /* down */
    movq    %rsi, %rax
    subq    %r9, %rax
    vmovsd  (%r14,%rax), %xmm7          /* front */
    movq    %rsi, %rax
    addq    %r9, %rax
    vmovsd  (%r14,%rax), %xmm8          /* back */

    /* Compute stencil using scalar operations */
    vaddsd  %xmm3, %xmm4, %xmm9         /* left+right */
    vaddsd  %xmm5, %xmm6, %xmm10        /* up+down */
    vaddsd  %xmm7, %xmm8, %xmm11        /* front+back */
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm9, %xmm11, %xmm9        /* sum_neighbors */
    vmulsd  %xmm0, %xmm9, %xmm9         /* *0.125 */
    vmulsd  %xmm1, %xmm2, %xmm10        /* center*0.25 */
    vaddsd  %xmm9, %xmm10, %xmm9        /* result */

    /* Store scalar result */
    vmovsd  %xmm9, (%r15,%rsi)

    addq    $8, %rsi
    decq    %r10
    jne     .Lscalar_loop

.Lj_next:
    incq    %rdx
    cmpq    %r11, %rdx
    jle     .Lj_loop

    incq    %rcx
    cmpq    %r11, %rcx
    jle     .Li_loop

    /* Swap input and output pointers for next half-step */
    xchgq   %r14, %r15
    decq    %rbp
    jne     .Lhalf_loop

    decq    %rbx
    jne     .Ltstep_loop

.Lend_tsteps:
    /* Epilogue: restore callee-saved registers */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
