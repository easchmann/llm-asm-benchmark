/* heat3d.S - 3D heat equation solver with AVX2 vectorization */
.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125
const_m2_0:
    .double -2.0, -2.0, -2.0, -2.0
const_1_0:
    .double 1.0, 1.0, 1.0, 1.0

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

    /* Allocate stack space for plane bases (32 bytes) and A/B pointers (16 bytes) */
    subq    $64, %rsp

    /* Save arguments */
    movq    %rdi, %r10          /* tsteps */
    movq    %rsi, %rbx          /* n */
    movq    %rdx, 48(%rsp)      /* A base */
    movq    %rcx, 56(%rsp)      /* B base */

    /* Compute strides: stride_j = n*8, stride_i = n*n*8 */
    movq    %rbx, %r8
    shlq    $3, %r8             /* r8 = stride_j = n*8 */
    movq    %rbx, %r9
    imulq   %rbx, %r9
    shlq    $3, %r9             /* r9 = stride_i = n*n*8 */

    /* Load constants into YMM registers */
    vmovapd const_0_125(%rip), %ymm0   /* 0.125 */
    vmovapd const_m2_0(%rip),  %ymm1   /* -2.0 */
    vmovapd const_1_0(%rip),   %ymm2   /* 1.0 */

    /* Outer loop over tsteps */
.L_tsteps_loop:
    /* Phase 1: src = A, dst = B */
    movq    48(%rsp), %r14      /* src = A */
    movq    56(%rsp), %r15      /* dst = B */
    call    .L_kernel           /* Inlined kernel via macro-like jump */

    /* Phase 2: src = B, dst = A */
    movq    56(%rsp), %r14      /* src = B */
    movq    48(%rsp), %r15      /* dst = A */
    call    .L_kernel

    /* Decrement tsteps and loop */
    decq    %r10
    jnz     .L_tsteps_loop

    /* Epilogue */
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* Kernel macro expanded as a subroutine (using call/ret for code reuse) */
/* Since we cannot call external functions, we use a local label and jump. */
/* We'll implement the kernel as a block of code jumped to via a register. */
/* But to avoid code duplication, we use a macro-like approach with a jump */
/* and a link register. We'll use r11 as link register. */
.L_kernel:
    /* r14 = src base, r15 = dst base */
    /* Register usage in kernel:
       rbx = n
       r8  = stride_j
       r9  = stride_i
       r10 = tsteps (preserved)
       r11 = i loop counter
       r12 = j loop counter
       r13 = k loop counter / vector iteration counter
       r14 = free (used for vector loop limit)
       r15 = free (used for temporary)
       rax, rcx, rdx, rbp, rdi, rsi = row pointers (6 registers)
       Stack at %rsp: 32 bytes for plane bases (src_im1, src_i, src_ip1, dst_i)
    */

    /* Initialize plane bases for i=1 */
    movq    %r14, (%rsp)           /* src_im1 = src */
    leaq    (%r14,%r9), %rax       /* src_i = src + stride_i */
    movq    %rax, 8(%rsp)
    leaq    (%rax,%r9), %rax       /* src_ip1 = src + 2*stride_i */
    movq    %rax, 16(%rsp)
    leaq    (%r15,%r9), %rax       /* dst_i = dst + stride_i */
    movq    %rax, 24(%rsp)

    /* Initialize i loop counter: n-2 */
    movq    %rbx, %r11
    subq    $2, %r11               /* r11 = n-2 */

.L_i_loop:
    /* Load plane bases from stack */
    movq    (%rsp), %rax           /* src_im1_plane */
    movq    8(%rsp), %rcx          /* src_i_plane */
    movq    16(%rsp), %rdx         /* src_ip1_plane */
    movq    24(%rsp), %rbp         /* dst_i_plane */

    /* Initialize row pointers for j=1 */
    leaq    (%rax,%r8), %rax       /* src_im1_row_j = src_im1_plane + stride_j */
    leaq    (%rcx,%r8), %rcx       /* src_i_row_j = src_i_plane + stride_j */
    leaq    (%rdx,%r8), %rdx       /* src_ip1_row_j = src_ip1_plane + stride_j */
    movq    %rcx, %rdi             /* src_i_row_jm1 = src_i_plane (j-1=0) */
    leaq    (%rcx,%r8), %rsi       /* src_i_row_jp1 = src_i_plane + 2*stride_j */
    leaq    (%rbp,%r8), %rbp       /* dst_i_row_j = dst_i_plane + stride_j */

    /* Initialize j loop counter: n-2 */
    movq    %rbx, %r12
    subq    $2, %r12               /* r12 = n-2 */

    /* Precompute vector loop limit: k_max_vec = (n-5)*8 (byte offset for last vector start) */
    /* We'll use r14 for this limit. Compute once per j loop? Actually same for all j. */
    /* Compute at start of i loop: */
    leaq    -5(%rbx), %r14         /* r14 = n-5 */
    shlq    $3, %r14               /* r14 = (n-5)*8 */

.L_j_loop:
    /* Vectorized k loop: process 4 doubles at a time */
    /* k byte offset starts at 8 (k=1) */
    movq    $8, %r13               /* k_offset = 8 */

    /* Check if vector loop should run: if k_offset <= (n-5)*8 */
    cmpq    %r14, %r13
    jg      .L_scalar_k_loop       /* No vector iterations if n < 6 */

.L_vector_k_loop:
    /* Load 7 vectors:
       center      = src_i_row_j + k_offset
       k_plus      = src_i_row_j + k_offset + 8
       k_minus     = src_i_row_j + k_offset - 8
       j_plus      = src_i_row_jp1 + k_offset
       j_minus     = src_i_row_jm1 + k_offset
       i_plus      = src_ip1_row_j + k_offset
       i_minus     = src_im1_row_j + k_offset
    */
    vmovupd (%rcx,%r13), %ymm3           /* center */
    vmovupd 8(%rcx,%r13), %ymm4          /* k_plus */
    vmovupd -8(%rcx,%r13), %ymm5         /* k_minus */
    vmovupd (%rsi,%r13), %ymm6           /* j_plus */
    vmovupd (%rdi,%r13), %ymm7           /* j_minus */
    vmovupd (%rdx,%r13), %ymm8           /* i_plus */
    vmovupd (%rax,%r13), %ymm9           /* i_minus */

    /* Compute:
       tmp1 = i_plus - 2*center + i_minus
       tmp2 = j_plus - 2*center + j_minus
       tmp3 = k_plus - 2*center + k_minus
       result = 0.125*(tmp1+tmp2+tmp3) + center
    */
    vmulpd  %ymm1, %ymm3, %ymm10         /* -2*center */
    vaddpd  %ymm8, %ymm9, %ymm11         /* i_plus + i_minus */
    vaddpd  %ymm10, %ymm11, %ymm11       /* tmp1 */
    vaddpd  %ymm6, %ymm7, %ymm12         /* j_plus + j_minus */
    vaddpd  %ymm10, %ymm12, %ymm12       /* tmp2 */
    vaddpd  %ymm4, %ymm5, %ymm13         /* k_plus + k_minus */
    vaddpd  %ymm10, %ymm13, %ymm13       /* tmp3 */
    vaddpd  %ymm11, %ymm12, %ymm11       /* tmp1+tmp2 */
    vaddpd  %ymm13, %ymm11, %ymm11       /* tmp1+tmp2+tmp3 */
    vmulpd  %ymm0, %ymm11, %ymm11        /* 0.125 * sum */
    vaddpd  %ymm3, %ymm11, %ymm11        /* + center */

    /* Store result to dst_i_row_j + k_offset */
    vmovupd %ymm11, (%rbp,%r13)

    /* Increment k_offset by 32 (4 doubles) */
    addq    $32, %r13
    cmpq    %r14, %r13
    jle     .L_vector_k_loop

    /* Scalar loop for remaining k (k from current k_offset/8 to n-2) */
    /* Convert byte offset back to element index: k = r13/8 */
    shrq    $3, %r13                     /* r13 = k index */
    /* Compute limit: n-1 (exclusive upper bound for interior) */
    leaq    -1(%rbx), %r15               /* r15 = n-1 */

.L_scalar_k_loop:
    cmpq    %r15, %r13
    jge     .L_end_k_loop

    /* Scalar computation for one k */
    /* Load all 7 values */
    vmovsd  (%rcx,%r13,8), %xmm3        /* center */
    vmovsd  8(%rcx,%r13,8), %xmm4       /* k_plus */
    vmovsd  -8(%rcx,%r13,8), %xmm5      /* k_minus */
    vmovsd  (%rsi,%r13,8), %xmm6        /* j_plus */
    vmovsd  (%rdi,%r13,8), %xmm7        /* j_minus */
    vmovsd  (%rdx,%r13,8), %xmm8        /* i_plus */
    vmovsd  (%rax,%r13,8), %xmm9        /* i_minus */

    /* Compute using scalar operations (we can use xmm registers) */
    vmulsd  %xmm1, %xmm3, %xmm10        /* -2*center (xmm1 is -2.0 broadcast) */
    vaddsd  %xmm8, %xmm9, %xmm11        /* i_plus + i_minus */
    vaddsd  %xmm10, %xmm11, %xmm11      /* tmp1 */
    vaddsd  %xmm6, %xmm7, %xmm12        /* j_plus + j_minus */
    vaddsd  %xmm10, %xmm12, %xmm12      /* tmp2 */
    vaddsd  %xmm4, %xmm5, %xmm13        /* k_plus + k_minus */
    vaddsd  %xmm10, %xmm13, %xmm13      /* tmp3 */
    vaddsd  %xmm11, %xmm12, %xmm11      /* tmp1+tmp2 */
    vaddsd  %xmm13, %xmm11, %xmm11      /* sum */
    vmulsd  %xmm0, %xmm11, %xmm11       /* 0.125 * sum */
    vaddsd  %xmm3, %xmm11, %xmm11       /* + center */

    /* Store */
    vmovsd  %xmm11, (%rbp,%r13,8)

    incq    %r13
    jmp     .L_scalar_k_loop

.L_end_k_loop:
    /* Update row pointers for next j */
    addq    %r8, %rax
    addq    %r8, %rcx
    addq    %r8, %rdx
    addq    %r8, %rdi
    addq    %r8, %rsi
    addq    %r8, %rbp

    decq    %r12
    jnz     .L_j_loop

    /* Update plane bases for next i: add stride_i to each */
    addq    %r9, (%rsp)
    addq    %r9, 8(%rsp)
    addq    %r9, 16(%rsp)
    addq    %r9, 24(%rsp)

    decq    %r11
    jnz     .L_i_loop

    /* Return from kernel */
    ret

.size heat3d, .-heat3d
