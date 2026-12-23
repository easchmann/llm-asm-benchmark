.section .rodata
.align 16
const_0_125:
    .double 0.125, 0.125
const_0_25:
    .double 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers (6 pushes = 48 bytes, keeps 16-byte alignment) */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to working registers */
    movq    %rdi, %rbx            /* RBX = tsteps */
    movq    %rsi, %r12            /* R12 = n (temporarily) */
    movq    %rdx, %r8             /* R8  = A base */
    movq    %rcx, %r9             /* R9  = B base */

    /* Precompute strides and interior size */
    imulq   $8, %rsi, %r13        /* R13 = stride_j = n * 8 */
    movq    %r12, %rax
    imulq   %r12, %rax            /* RAX = n * n */
    imulq   $8, %rax, %r14        /* R14 = stride_i = n * n * 8 */
    subq    $2, %r12, %r15        /* R15 = interior_size = n - 2 */

    /* Load vector constants (SSE2, 128-bit) */
    movupd  const_0_125(%rip), %xmm8   /* 0.125 x2 */
    movupd  const_0_25(%rip),  %xmm9   /* 0.25  x2 */

    /* Half-step counter (reused each tstep) */
    movq    $2, %r12                /* R12 = 2 */

    /* ===================== tsteps loop ===================== */
.tsteps_loop:
    /* ===================== half-step loop (2 iterations) ===================== */
.half_step_loop:
    /* Push current src (R8) and dst (R9) bases; kernel reads [rsp+8]=src, [rsp]=dst */
    pushq   %r8
    pushq   %r9

    /* ---- Stencil kernel for one half-step ---- */
    /* Stack at entry: [rsp] = dst_base, [rsp+8] = src_base */

    /* ---- Initialization for i=1, j=1 ---- */
    movq    8(%rsp), %rax           /* RAX = src_base */
    movq    (%rsp), %rcx            /* RCX = dst_base */

    /* P_center (RDI) = src + stride_i + stride_j */
    leaq    (%rax,%r14,1), %rdi
    addq    %r13, %rdi

    /* P_ip1 (RSI) = src + 2*stride_i + stride_j */
    leaq    (%rax,%r14,2), %rsi
    addq    %r13, %rsi

    /* P_im1 (RDX) = src + stride_j */
    leaq    (%rax,%r13,1), %rdx

    /* P_jp1 (R8) = src + stride_i + 2*stride_j */
    leaq    (%rax,%r14,1), %r8
    addq    %r13, %r8
    addq    %r13, %r8

    /* P_jm1 (R9) = src + stride_i */
    leaq    (%rax,%r14,1), %r9

    /* P_dst (RBP) = dst + stride_i + stride_j */
    leaq    (%rcx,%r14,1), %rbp
    addq    %r13, %rbp

    /* i loop counter starts at 1 */
    movq    $1, %r10                /* R10 = i */

.i_loop:
    /* j loop counter starts at 1 */
    movq    $1, %r11                /* R11 = j */

.j_loop:
    /* ---- k loop: vector (2 doubles) + scalar ---- */
    movq    $1, %rax                /* RAX = k index (1-based) */

.vector_loop:
    /* Check if RAX+1 <= interior_size (R15) for 2-element vector */
    leaq    1(%rax), %rcx
    cmpq    %r15, %rcx
    jg      .scalar_loop

    /* Load 7 vectors (unaligned, 128-bit, 2 doubles each) */
    movupd  (%rdi,%rax,8), %xmm0        /* center */
    movupd  -8(%rdi,%rax,8), %xmm1      /* k-1 */
    movupd  8(%rdi,%rax,8), %xmm2       /* k+1 */
    movupd  (%rsi,%rax,8), %xmm3        /* i+1 */
    movupd  (%rdx,%rax,8), %xmm4        /* i-1 */
    movupd  (%r8,%rax,8), %xmm5         /* j+1 */
    movupd  (%r9,%rax,8), %xmm6         /* j-1 */

    /* Compute: sum_neighbors = ip1 + im1 + jp1 + jm1 + kp1 + km1 */
    movapd  %xmm3, %xmm7
    addpd   %xmm4, %xmm7
    addpd   %xmm5, %xmm7
    addpd   %xmm6, %xmm7
    addpd   %xmm2, %xmm7
    addpd   %xmm1, %xmm7

    /* sum_neighbors * 0.125 */
    mulpd   %xmm8, %xmm7

    /* center * 0.25 */
    mulpd   %xmm9, %xmm0

    /* result = center*0.25 + sum_neighbors*0.125 */
    addpd   %xmm0, %xmm7

    /* Store result */
    movupd  %xmm7, (%rbp,%rax,8)

    /* Next vector chunk (2 elements) */
    addq    $2, %rax
    jmp     .vector_loop

.scalar_loop:
    cmpq    %r15, %rax
    jg      .end_k_loop

    /* Scalar loads (low 64 bits of XMM registers) */
    movsd   (%rdi,%rax,8), %xmm0        /* center */
    movsd   -8(%rdi,%rax,8), %xmm1      /* k-1 */
    movsd   8(%rdi,%rax,8), %xmm2       /* k+1 */
    movsd   (%rsi,%rax,8), %xmm3        /* i+1 */
    movsd   (%rdx,%rax,8), %xmm4        /* i-1 */
    movsd   (%r8,%rax,8), %xmm5         /* j+1 */
    movsd   (%r9,%rax,8), %xmm6         /* j-1 */

    /* Scalar arithmetic (SSE2 two-operand syntax) */
    movapd  %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm1, %xmm7

    mulsd   %xmm8, %xmm7         /* *0.125 (uses low 64 bits of xmm8) */
    mulsd   %xmm9, %xmm0         /* center*0.25 */
    addsd   %xmm0, %xmm7

    movsd   %xmm7, (%rbp,%rax,8)

    incq    %rax
    jmp     .scalar_loop

.end_k_loop:
    /* ---- Advance j: add stride_j to all six row pointers ---- */
    addq    %r13, %rdi
    addq    %r13, %rsi
    addq    %r13, %rdx
    addq    %r13, %r8
    addq    %r13, %r9
    addq    %r13, %rbp

    incq    %r11
    cmpq    %r15, %r11
    jle     .j_loop

    /* ---- End of j loop: pointers are at j = interior_size+1 ---- */
    /* Compute adjust = interior_size * stride_j (bytes) */
    movq    %r15, %rcx
    imulq   %r13, %rcx

    /* Subtract adjust to return to j=1 for current i */
    subq    %rcx, %rdi
    subq    %rcx, %rsi
    subq    %rcx, %rdx
    subq    %rcx, %r8
    subq    %rcx, %r9
    subq    %rcx, %rbp

    /* ---- Update pointers for next i (i+1) ---- */
    /* Use RCX as temp to save old_P_center */
    movq    %rdi, %rcx        /* RCX = old_P_center */
    movq    %rsi, %rdi        /* RDI = new_P_center = old_P_ip1 */
    addq    %r14, %rsi        /* RSI = new_P_ip1 = old_P_ip1 + stride_i */
    movq    %rcx, %rdx        /* RDX = new_P_im1 = old_P_center */
    addq    %r14, %r8         /* R8  = new_P_jp1 = old_P_jp1 + stride_i */
    addq    %r14, %r9         /* R9  = new_P_jm1 = old_P_jm1 + stride_i */
    addq    %r14, %rbp        /* RBP = new_P_dst = old_P_dst + stride_i */

    incq    %r10
    cmpq    %r15, %r10
    jle     .i_loop

    /* ---- End of stencil kernel ---- */
    /* Pop dst then src → swaps R8 and R9 for next half-step */
    popq    %r8
    popq    %r9

    decq    %r12
    jne     .half_step_loop

    /* End of half-step loop, decrement tsteps */
    decq    %rbx
    jne     .tsteps_loop

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
