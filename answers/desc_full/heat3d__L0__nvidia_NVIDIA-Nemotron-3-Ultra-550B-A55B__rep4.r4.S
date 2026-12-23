.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_0_25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ------------------- Prologue ------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp          /* Stack frame for loop invariants */

    /* ------------------- Arguments ------------------- */
    movq    %rdi, %r14         /* tsteps */
    movq    %rsi, %r15         /* n */
    movq    %rdx, %r12         /* A (will become current src) */
    movq    %rcx, %r13         /* B (will become current dst) */

    /* ------------------- Strides ------------------- */
    movq    %r15, %rax
    imulq   %r15, %rax
    salq    $3, %rax
    movq    %rax, %rbx         /* stride_i = n*n*8 */

    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, %rbp         /* stride_j = n*8 */

    /* ------------------- Vector / Scalar Limits ------------------- */
    /* vec_end_offset = ((n-2) & ~3) * 8 + 8 */
    movq    %r15, %rax
    subq    $2, %rax
    andq    $-4, %rax
    salq    $3, %rax
    addq    $8, %rax
    movq    %rax, %r10         /* vec_end_offset (keep in register) */
    movq    %rax, 16(%rsp)     /* backup on stack */

    /* scalar_limit_offset = (n-2) * 8 */
    movq    %r15, %rax
    subq    $2, %rax
    salq    $3, %rax
    movq    %rax, %r11         /* scalar_limit_offset (keep in register) */
    movq    %rax, 24(%rsp)     /* backup on stack */

    /* ------------------- Constants ------------------- */
    vmovapd c_0_125(%rip), %ymm14
    vmovapd c_0_25(%rip),  %ymm15

    /* ==================== TIMESTEP LOOP ==================== */
.tstep_loop:
    movq    $2, 32(%rsp)       /* half-step counter = 2 */

.half_step_loop:
    /* ----- Half-step: compute %r13 (dst) from %r12 (src) ----- */

    /* Compute center_base_i_end = src + (n-1)*stride_i */
    movq    %r15, %rax
    decq    %rax
    imulq   %rbx, %rax
    addq    %r12, %rax
    movq    %rax, 0(%rsp)      /* store center_base_i_end */

    /* Initialize center_base_i (i=1) and dst_base_i (i=1) */
    leaq    (%r12,%rbx), %rsi  /* center_base_i = src + stride_i */
    leaq    (%r13,%rbx), %rdi  /* dst_base_i   = dst + stride_i */

.i_loop:
    /* Save center_base_i and dst_base_i for next i iteration */
    movq    %rsi, 40(%rsp)
    movq    %rdi, 48(%rsp)

    /* Compute C_curr_end = center_base_i + (n-1)*stride_j */
    movq    %r15, %rax
    decq    %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    movq    %rax, 8(%rsp)      /* store C_curr_end */

    /* Set up pointers for j=1 */
    leaq    (%rsi,%rbp), %rax          /* C_curr   = center_base_i + stride_j */
    leaq    (%rax,%rbp), %rcx          /* C_next   = C_curr + stride_j */
    movq    %rsi, %rdx                 /* C_prev   = center_base_i */
    leaq    (%rdi,%rbp), %r8           /* Dst_curr = dst_base_i + stride_j */
    leaq    (%rax,%rbx), %rsi          /* Iplus_curr = C_curr + stride_i */
    movq    %rax, %rdi
    subq    %rbx, %rdi                 /* Iminus_curr = C_curr - stride_i */
    movq    $8, %r9                    /* k_offset = 8 (first interior element) */

.j_loop:
    /* ------------------- k vector loop ------------------- */
.k_vec_loop:
    cmpq    %r10, %r9
    jge     .k_scalar_loop

    vmovupd (%rax,%r9), %ymm0            /* center */
    vmovupd (%rsi,%r9), %ymm1            /* iplus */
    vaddpd  (%rdi,%r9), %ymm1, %ymm1     /* + iminus */
    vaddpd  (%rcx,%r9), %ymm1, %ymm1     /* + jplus */
    vaddpd  (%rdx,%r9), %ymm1, %ymm1     /* + jminus */
    vaddpd  8(%rax,%r9), %ymm1, %ymm1    /* + kplus */
    vaddpd  -8(%rax,%r9), %ymm1, %ymm1   /* + kminus */
    vmulpd  %ymm14, %ymm1, %ymm1         /* * 0.125 */
    vmulpd  %ymm15, %ymm0, %ymm0         /* center * 0.25 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r9)             /* store */
    addq    $32, %r9
    jmp     .k_vec_loop

.k_scalar_loop:
    cmpq    %r11, %r9
    jg      .k_scalar_done

    vmovsd  (%rax,%r9), %xmm0
    vmovsd  (%rsi,%r9), %xmm1
    vaddsd  (%rdi,%r9), %xmm1, %xmm1
    vaddsd  (%rcx,%r9), %xmm1, %xmm1
    vaddsd  (%rdx,%r9), %xmm1, %xmm1
    vaddsd  8(%rax,%r9), %xmm1, %xmm1
    vaddsd  -8(%rax,%r9), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r9)
    addq    $8, %r9
    jmp     .k_scalar_loop

.k_scalar_done:
    /* ------------------- Update pointers for next j ------------------- */
    movq    %rax, %rdx          /* C_prev = C_curr */
    movq    %rcx, %rax          /* C_curr = C_next */
    addq    %rbp, %rcx          /* C_next += stride_j */
    addq    %rbp, %rsi          /* Iplus_curr += stride_j */
    addq    %rbp, %rdi          /* Iminus_curr += stride_j */
    addq    %rbp, %r8           /* Dst_curr += stride_j */
    movq    $8, %r9             /* reset k_offset */

    /* Check if we reached the last interior row */
    cmpq    8(%rsp), %rax       /* compare C_curr with C_curr_end */
    jne     .j_loop

    /* ------------------- Next i ------------------- */
    movq    40(%rsp), %rsi      /* restore center_base_i */
    movq    48(%rsp), %rdi      /* restore dst_base_i */
    addq    %rbx, %rsi          /* center_base_i += stride_i */
    addq    %rbx, %rdi          /* dst_base_i += stride_i */

    cmpq    0(%rsp), %rsi       /* compare with center_base_i_end */
    jne     .i_loop

    /* ----- End of half-step: swap src and dst ----- */
    xchgq   %r12, %r13

    /* Decrement half-step counter */
    decq    32(%rsp)
    jnz     .half_step_loop

    /* ------------------- Next timestep ------------------- */
    decq    %r14
    jnz     .tstep_loop

    /* ------------------- Epilogue ------------------- */
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
