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

    /* ------------------- Arguments ------------------- */
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rdi, %r14          /* tsteps */
    movq    %rsi, %r15          /* n */
    movq    %rdx, %r12          /* A (src for first half-step) */
    movq    %rcx, %r13          /* B (dst for first half-step) */

    /* ------------------- Constants ------------------- */
    vmovapd c_0_125(%rip), %ymm14   /* 0.125 */
    vmovapd c_0_25(%rip),  %ymm15   /* 0.25 */

    /* ------------------- Strides ------------------- */
    movq    %r15, %rax
    imulq   %r15, %rax            /* n*n */
    salq    $3, %rax              /* n*n*8 */
    movq    %rax, %rbx            /* stride_i = n*n*8 */

    movq    %r15, %rax
    salq    $3, %rax              /* n*8 */
    movq    %rax, %rbp            /* stride_j = n*8 */

    /* ------------------- Loop limits (store in red zone) ------------------- */
    movq    %r15, %rax
    decq    %rax                  /* n-1 */
    movq    %rax, -8(%rsp)        /* limit_i = limit_j = n-1 */

    /* vec_end_offset = 8 + ((n-2) & ~3) * 8 */
    movq    %r15, %rax
    subq    $2, %rax
    andq    $-4, %rax
    salq    $3, %rax
    addq    $8, %rax
    movq    %rax, -16(%rsp)       /* vec_end_offset */

    /* scalar_limit_offset = (n-2) * 8 */
    movq    %r15, %rax
    subq    $2, %rax
    salq    $3, %rax
    movq    %rax, -24(%rsp)       /* scalar_limit_offset */

    /* ==================== TIMESTEP LOOP ==================== */
.tstep_loop:
    /* ----- First half-step: B from A (src=%r12=A, dst=%r13=B) ----- */
    call    .half_step

    /* Swap src and dst for second half-step */
    xchgq   %r12, %r13

    /* ----- Second half-step: A from B (src=%r12=B, dst=%r13=A) ----- */
    call    .half_step

    /* Swap back for next timestep */
    xchgq   %r12, %r13

    decq    %r14
    jnz     .tstep_loop

    /* ------------------- Epilogue ------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ==================== HALF-STEP SUBROUTINE (internal) ==================== */
/* Uses registers:
 * %r12 = src base
 * %r13 = dst base
 * %rbx = stride_i
 * %rbp = stride_j
 * %r15 = n
 * %r14 = tsteps (preserved)
 * %ymm14 = 0.125
 * %ymm15 = 0.25
 * Stack: -8(%rsp)=limit, -16(%rsp)=vec_end, -24(%rsp)=scalar_limit, -32(%rsp)=C_curr_end
 * Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %ymm0-%ymm1
 */
.align 16
.half_step:
    /* i-loop: i = 1 .. n-2 */
    leaq    (%r12,%rbx), %rsi       /* center_base_i = src + stride_i (i=1) */
    leaq    (%r13,%rbx), %rdi       /* dst_base_i   = dst + stride_i */
    movq    $1, %r8                 /* i = 1 */

.i_loop:
    /* j-loop: j = 1 .. n-2 */
    /* Initialize running pointers for j=1:
     * C_curr = center_base_i + stride_j
     * C_next = center_base_i + 2*stride_j
     * C_prev = center_base_i
     * Iplus_curr = C_curr + stride_i
     * Iminus_curr = C_curr - stride_i
     * Dst_curr = dst_base_i + stride_j
     */
    leaq    (%rsi,%rbp), %r10       /* C_curr */
    leaq    (%r10,%rbp), %r11       /* C_next */
    movq    %rsi, %rax              /* C_prev */
    leaq    (%r10,%rbx), %rcx       /* Iplus_curr */
    movq    %r10, %rdx
    subq    %rbx, %rdx              /* Iminus_curr */
    leaq    (%rdi,%rbp), %r9        /* Dst_curr */

    /* Compute C_curr_end = center_base_i + (n-1)*stride_j */
    movq    %r15, %r10
    decq    %r10                    /* n-1 */
    imulq   %rbp, %r10              /* (n-1)*stride_j */
    addq    %rsi, %r10              /* center_base_i + ... */
    movq    %r10, -32(%rsp)         /* C_curr_end */

    /* %r10, %r11, %rax, %rcx, %rdx, %r9 hold the 6 pointers.
     * %rsi = center_base_i, %rdi = dst_base_i, %r8 = i counter.
     * %rbx = stride_i, %rbp = stride_j.
     */

.j_loop:
    /* ----- k vector loop ----- */
    /* Move pointers to k-loop registers:
     * %rax = C_curr
     * %rcx = Iplus_curr
     * %rdx = Iminus_curr
     * %rsi = C_next (jplus)
     * %rdi = C_prev (jminus)
     * %r8  = Dst_curr
     * %r9  = k_offset
     * %r10 = vec_end_offset
     * %r11 = scalar_limit_offset
     */
    movq    %r10, %rsi              /* C_next -> %rsi */
    movq    %rax, %rdi              /* C_prev -> %rdi */
    movq    %r9, %r8                /* Dst_curr -> %r8 */
    /* %rax is C_curr, %rcx, %rdx already correct */
    movq    -16(%rsp), %r10         /* vec_end_offset -> %r10 */
    movq    -24(%rsp), %r11         /* scalar_limit_offset -> %r11 */
    movq    $8, %r9                 /* k_offset = 8 */

.k_vec_loop:
    cmpq    %r10, %r9
    jge     .k_scalar_loop

    vmovupd (%rax,%r9), %ymm0           /* center */
    vmovupd (%rcx,%r9), %ymm1           /* iplus */
    vaddpd  (%rdx,%r9), %ymm1, %ymm1    /* + iminus */
    vaddpd  (%rsi,%r9), %ymm1, %ymm1    /* + jplus */
    vaddpd  (%rdi,%r9), %ymm1, %ymm1    /* + jminus */
    vaddpd  8(%rax,%r9), %ymm1, %ymm1   /* + kplus */
    vaddpd  -8(%rax,%r9), %ymm1, %ymm1  /* + kminus */
    vmulpd  %ymm14, %ymm1, %ymm1        /* *0.125 */
    vmulpd  %ymm15, %ymm0, %ymm0        /* center *0.25 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r9)            /* store to dst */
    addq    $32, %r9
    jmp     .k_vec_loop

.k_scalar_loop:
    cmpq    %r11, %r9
    jg      .k_scalar_done

    vmovsd  (%rax,%r9), %xmm0
    vmovsd  (%rcx,%r9), %xmm1
    vaddsd  (%rdx,%r9), %xmm1, %xmm1
    vaddsd  (%rsi,%r9), %xmm1, %xmm1
    vaddsd  (%rdi,%r9), %xmm1, %xmm1
    vaddsd  8(%rax,%r9), %xmm1, %xmm1
    vaddsd  -8(%rax,%r9), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r9)
    addq    $8, %r9
    jmp     .k_scalar_loop

.k_scalar_done:
    /* ----- Update running pointers for next j ----- */
    /* C_prev = C_curr
     * C_curr = C_next
     * C_next = C_next + stride_j
     * Iplus_curr = Iplus_curr + stride_j
     * Iminus_curr = Iminus_curr + stride_j
     * Dst_curr = Dst_curr + stride_j
     */
    movq    %rax, %rdi              /* C_prev = C_curr */
    movq    %rsi, %rax              /* C_curr = C_next */
    addq    %rbp, %rsi              /* C_next += stride_j */
    addq    %rbp, %rcx              /* Iplus_curr += stride_j */
    addq    %rbp, %rdx              /* Iminus_curr += stride_j */
    addq    %rbp, %r8               /* Dst_curr += stride_j */

    /* Check if C_curr reached C_curr_end */
    cmpq    -32(%rsp), %rax
    jne     .j_loop

    /* ----- Next i ----- */
    addq    %rbx, %rsi              /* center_base_i += stride_i */
    addq    %rbx, %rdi              /* dst_base_i += stride_i */
    incq    %r8                     /* i++ */
    cmpq    -8(%rsp), %r8           /* compare with limit (n-1) */
    jne     .i_loop

    ret

.size heat3d, .-heat3d
