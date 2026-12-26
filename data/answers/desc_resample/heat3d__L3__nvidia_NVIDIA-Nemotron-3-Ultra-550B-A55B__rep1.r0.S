.section .rodata
.LC0:
    .double 0.125

.section .text
.global heat3d
heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Register assignment:
       %rbx = tsteps
       %r12 = n
       %r13 = A (pA)
       %r14 = B (pB)
       %r15 = n_sq (temporarily), then base_i_src
       %rbp = base_i_dst
       %r8  = stride_j (n*8)
       %r9  = stride_i (n_sq*8)
       %r10 = i counter
       %r11 = vec_count
       %rax = j counter
       %rcx = base_src (running)
       %rdx = base_dst (running)
       %rsi = src_base (current pass)
       %rdi = dst_base (current pass)
    */

    movq    %rdi, %rbx            /* tsteps */
    movq    %rsi, %r12            /* n */
    movq    %rdx, %r13            /* pA */
    movq    %rcx, %r14            /* pB */

    /* Compute n_sq = n * n */
    movq    %r12, %rax
    imulq   %r12, %rax
    movq    %rax, %r15            /* n_sq (in %r15 temporarily) */

    /* stride_j = n * 8 */
    movq    %r12, %r8
    shlq    $3, %r8

    /* stride_i = n_sq * 8 */
    movq    %r15, %r9
    shlq    $3, %r9

    /* vec_count = (n-2) / 4 */
    movq    %r12, %rax
    subq    $2, %rax
    shrq    $2, %rax
    movq    %rax, %r11            /* vec_count */

    /* Load constant 0.125 into YMM8 (and XMM8) */
    vbroadcastsd .LC0(%rip), %ymm8

    /* Main loop over tsteps */
    testq   %rbx, %rbx
    jz      .Lend_tsteps

.Ltsteps_loop:
    /* Two passes per iteration: first A->B, then B->A */
    movq    %r13, %rsi            /* src_base = A */
    movq    %r14, %rdi            /* dst_base = B */
    movq    $2, %rcx              /* pass counter */

.Lpass_loop:
    /* ---- Kernel for one pass (src_base in %rsi, dst_base in %rdi) ---- */

    /* i loop: i = 1 .. n-2 */
    leaq    (%rsi, %r9), %r15     /* base_i_src = src_base + stride_i (i=1) */
    leaq    (%rdi, %r9), %rbp     /* base_i_dst = dst_base + stride_i */
    movq    %r12, %r10
    subq    $2, %r10              /* i counter = n-2 */

.Li_loop:
    /* j loop: j = 1 .. n-2 */
    leaq    (%r15, %r8), %rcx     /* base_src for j=1 */
    leaq    (%rbp, %r8), %rdx     /* base_dst for j=1 */
    movq    %r12, %rax
    subq    $2, %rax              /* j counter = n-2 */

.Lj_loop:
    /* Vector loop over k (step 4) */
    pushq   %r10                  /* save i counter */
    pushq   %rcx                  /* save initial base_src */
    movq    %r11, %r10            /* vec_count -> %r10 (vector loop counter) */
    testq   %r10, %r10
    jz      .Lvec_done

.Lvec_loop:
    vmovupd (%rcx), %ymm0                 /* center */
    vmovupd -8(%rcx), %ymm1               /* left */
    vmovupd 8(%rcx), %ymm2                /* right */
    vmovupd (%rcx, %r8, -1), %ymm3        /* down (j-1) */
    vmovupd (%rcx, %r8), %ymm4            /* up (j+1) */
    vmovupd (%rcx, %r9, -1), %ymm5        /* back (i-1) */
    vmovupd (%rcx, %r9), %ymm6            /* front (i+1) */

    vaddpd  %ymm2, %ymm1, %ymm1           /* left + right */
    vaddpd  %ymm4, %ymm3, %ymm3           /* down + up */
    vaddpd  %ymm6, %ymm5, %ymm5           /* back + front */
    vaddpd  %ymm3, %ymm1, %ymm1           /* + down+up */
    vaddpd  %ymm5, %ymm1, %ymm1           /* + back+front */

    vaddpd  %ymm0, %ymm0, %ymm0           /* 2*center */
    vaddpd  %ymm0, %ymm1, %ymm1           /* sum + 2*center */

    vmulpd  %ymm8, %ymm1, %ymm1           /* *0.125 */
    vmovupd %ymm1, (%rdx)                 /* store to dst */

    addq    $32, %rcx                     /* advance k by 4 */
    addq    $32, %rdx
    decq    %r10
    jnz     .Lvec_loop

.Lvec_done:
    popq    %r15                          /* %r15 = initial base_src */
    popq    %r10                          /* restore i counter */

    /* Compute limit for scalar loop: limit = initial_base_src + (n-1)*8 = %r15 + %r8 - 8 */
    leaq    -8(%r15, %r8), %r15

    /* Scalar loop for remaining k (0..3 iterations) */
    cmpq    %rcx, %r15
    jle     .Lscalar_done                 /* no scalar work if rcx >= limit */

.Lscalar_loop:
    movsd   (%rcx), %xmm0                 /* center */
    movsd   -8(%rcx), %xmm1               /* left */
    addsd   8(%rcx), %xmm1                /* + right */
    addsd   (%rcx, %r8, -1), %xmm1        /* + down */
    addsd   (%rcx, %r8), %xmm1            /* + up */
    addsd   (%rcx, %r9, -1), %xmm1        /* + back */
    addsd   (%rcx, %r9), %xmm1            /* + front */

    addsd   %xmm0, %xmm0                  /* 2*center */
    addsd   %xmm0, %xmm1                  /* sum + 2*center */
    mulsd   %xmm8, %xmm1                  /* *0.125 */
    movsd   %xmm1, (%rdx)                 /* store */

    addq    $8, %rcx
    addq    $8, %rdx
    cmpq    %rcx, %r15
    jg      .Lscalar_loop

.Lscalar_done:
    /* Next j: base_src += stride_j, base_dst += stride_j */
    addq    %r8, %rcx
    addq    %r8, %rdx
    decq    %rax
    jnz     .Lj_loop

    /* Next i: base_i_src += stride_i, base_i_dst += stride_i */
    addq    %r9, %r15
    addq    %r9, %rbp
    decq    %r10
    jnz     .Li_loop

    /* ---- End of kernel ---- */

    /* Swap src and dst for next pass */
    xchgq   %rsi, %rdi
    decq    %rcx
    jnz     .Lpass_loop

    /* Next tstep */
    decq    %rbx
    jnz     .Ltsteps_loop

.Lend_tsteps:
    /* Epilogue */
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
