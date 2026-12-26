/* heat3d.s - 3D heat equation solver with AVX2 vectorization and loop unrolling */
.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ===== Prologue: save callee-saved registers ===== */
    pushq   %rbx                /* tsteps counter */
    pushq   %rbp                /* i loop index */
    pushq   %r12                /* n */
    pushq   %r13                /* j loop index */
    pushq   %r14                /* stride_i = 8 * n * n */
    pushq   %r15                /* stride_j = 8 * n */
    /* Stack is now 16-byte aligned (6*8=48 bytes pushed) */

    /* ===== Argument setup ===== */
    movq    %rdi, %rbx          /* %rbx = tsteps */
    movq    %rsi, %r12          /* %r12 = n */
    movq    %rdx, %rsi          /* %rsi = src (A) */
    movq    %rcx, %rdi          /* %rdi = dst (B) */

    /* ===== Compute strides (bytes) ===== */
    movq    %r12, %r15          /* %r15 = n */
    imulq   $8, %r15, %r15      /* %r15 = stride_j = 8 * n */
    movq    %r15, %r14          /* %r14 = stride_j */
    imulq   %r12, %r14          /* %r14 = stride_i = 8 * n * n */

    /* ===== Broadcast constant 0.125 to %ymm8 ===== */
    vmovsd  .LC0(%rip), %xmm8   /* load 0.125 */
    vbroadcastsd %xmm8, %ymm8   /* broadcast to all 4 lanes */

    /* ===== Outer time-step loop ===== */
.L_t_loop:
    /* Two passes per time step: pass 0 (A->B), pass 1 (B->A) */
    movq    $2, %rcx            /* pass counter in %rcx (caller-saved) */
.L_pass_loop:
    /* Allocate 16 bytes on stack for vector_limit_bytes and n_interior_bytes */
    subq    $16, %rsp
    /* 8(%rsp) = n_interior_bytes, (%rsp) = vector_limit_bytes */

    /* Precompute loop bounds for k loop (once per pass) */
    movq    %r12, %rax
    subq    $2, %rax            /* %rax = n_interior */
    /* n_interior_bytes = n_interior * 8 */
    shlq    $3, %rax
    movq    %rax, 8(%rsp)       /* save n_interior_bytes */

    /* vector_limit_bytes = (n_interior & ~3) * 8 */
    movq    %r12, %rax
    subq    $2, %rax            /* n_interior */
    andq    $-4, %rax           /* round down to multiple of 4 */
    shlq    $3, %rax            /* *8 -> bytes */
    movq    %rax, (%rsp)        /* save vector_limit_bytes */

    /* ===== i loop: i = 1 .. n-2 ===== */
    movq    $1, %rbp            /* %rbp = i = 1 */
.L_i_loop:
    /* Compute i * stride_i */
    movq    %rbp, %r10          /* %r10 = i (temp) */
    imulq   %r14, %r10          /* %r10 = i * stride_i */

    /* Initialize plane base pointers for j=1 */
    /* src_base = %rsi, dst_base = %rdi */
    leaq    (%rsi, %r10), %r8   /* %r8 = src + i*stride_i */
    leaq    (%rdi, %r10), %rdx  /* %rdx = dst + i*stride_i */

    /* base_i = src + i*stride_i + 1*stride_j */
    leaq    (%r8, %r15), %r9    /* %r9 = base_i (src plane i, j=1) */
    /* base_im1 = base_i - stride_i */
    movq    %r9, %r8
    subq    %r14, %r8           /* %r8 = base_im1 (src plane i-1, j=1) */
    /* base_ip1 = base_i + stride_i */
    leaq    (%r9, %r14), %r10   /* %r10 = base_ip1 (src plane i+1, j=1) */
    /* base_jm1 = base_i - stride_j */
    movq    %r9, %r11
    subq    %r15, %r11          /* %r11 = base_jm1 (src plane i, j=0) */
    /* base_jp1 = base_i + stride_j */
    leaq    (%r9, %r15), %rcx   /* %rcx = base_jp1 (src plane i, j=2) */
    /* dst_plane_base = dst + i*stride_i + 1*stride_j */
    leaq    (%rdx, %r15), %rdx  /* %rdx = dst plane base for j=1 */

    /* ===== j loop: j = 1 .. n-2 ===== */
    movq    $1, %r13            /* %r13 = j = 1 */
.L_j_loop:
    /* ===== k vector loop: process 8 doubles per iteration (2x 4 doubles) ===== */
    /* Start at k=1 => byte offset = 8 */
    movq    $8, %rax            /* %rax = byte offset for k */
.L_k_vector_loop:
    cmpq    (%rsp), %rax        /* compare with vector_limit_bytes */
    jae     .L_k_vector_done    /* if offset >= limit, exit vector loop */

    /* ---- First 4 elements (offset) ---- */
    vmovupd (%r9, %rax), %ymm0
    vmovupd -8(%r9, %rax), %ymm1
    vmovupd 8(%r9, %rax), %ymm2

    vaddpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    vsubpd  %ymm4, %ymm3, %ymm3

    vmovupd (%r11, %rax), %ymm1
    vmovupd (%rcx, %rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3

    vmovupd (%r8, %rax), %ymm1
    vmovupd (%r10, %rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3

    vmulpd  %ymm8, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx, %rax)

    /* Prefetch next cache line (64 bytes ahead) for all planes */
    prefetcht0 64(%r9, %rax)
    prefetcht0 64(%r11, %rax)
    prefetcht0 64(%rcx, %rax)
    prefetcht0 64(%r8, %rax)
    prefetcht0 64(%r10, %rax)
    prefetcht0 64(%rdx, %rax)

    addq    $32, %rax           /* advance by 4 doubles (32 bytes) */

    cmpq    (%rsp), %rax
    jae     .L_k_vector_done

    /* ---- Second 4 elements (offset) ---- */
    vmovupd (%r9, %rax), %ymm0
    vmovupd -8(%r9, %rax), %ymm1
    vmovupd 8(%r9, %rax), %ymm2

    vaddpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    vsubpd  %ymm4, %ymm3, %ymm3

    vmovupd (%r11, %rax), %ymm1
    vmovupd (%rcx, %rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3

    vmovupd (%r8, %rax), %ymm1
    vmovupd (%r10, %rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3

    vmulpd  %ymm8, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx, %rax)

    /* Prefetch next cache line */
    prefetcht0 64(%r9, %rax)
    prefetcht0 64(%r11, %rax)
    prefetcht0 64(%rcx, %rax)
    prefetcht0 64(%r8, %rax)
    prefetcht0 64(%r10, %rax)
    prefetcht0 64(%rdx, %rax)

    addq    $32, %rax
    jmp     .L_k_vector_loop

.L_k_vector_done:
    /* ===== k scalar loop: process remaining 1-3 elements ===== */
.L_k_scalar_loop:
    cmpq    8(%rsp), %rax
    jae     .L_k_scalar_done

    vmovsd  (%r9, %rax), %xmm0
    vmovsd  -8(%r9, %rax), %xmm1
    vmovsd  8(%r9, %rax), %xmm2

    vaddsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm0, %xmm0, %xmm4
    vsubsd  %xmm4, %xmm3, %xmm3

    vmovsd  (%r11, %rax), %xmm1
    vmovsd  (%rcx, %rax), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vsubsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

    vmovsd  (%r8, %rax), %xmm1
    vmovsd  (%r10, %rax), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vsubsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

    vmulsd  %xmm8, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3

    vmovsd  %xmm3, (%rdx, %rax)

    addq    $8, %rax
    jmp     .L_k_scalar_loop

.L_k_scalar_done:
    /* ===== Advance plane pointers for next j ===== */
    addq    %r15, %r8           /* base_im1 += stride_j */
    addq    %r15, %r9           /* base_i   += stride_j */
    addq    %r15, %r10          /* base_ip1 += stride_j */
    addq    %r15, %r11          /* base_jm1 += stride_j */
    addq    %r15, %rcx          /* base_jp1 += stride_j */
    addq    %r15, %rdx          /* dst_plane_base += stride_j */

    /* Next j */
    incq    %r13
    /* j loop condition: j < n-1 (i.e., j <= n-2) */
    movq    %r12, %rax
    decq    %rax                /* n-1 */
    cmpq    %rax, %r13
    jl      .L_j_loop

    /* ===== Next i ===== */
    incq    %rbp
    /* i loop condition: i < n-1 (i.e., i <= n-2) */
    movq    %r12, %rax
    decq    %rax                /* n-1 */
    cmpq    %rax, %rbp
    jl      .L_i_loop

    /* ===== End of pass: deallocate stack temps, swap src/dst ===== */
    addq    $16, %rsp

    /* Swap %rsi and %rdi for next pass */
    xchgq   %rsi, %rdi

    /* Next pass */
    decq    %rcx                /* pass counter */
    jnz     .L_pass_loop

    /* ===== Next time step ===== */
    decq    %rbx
    jnz     .L_t_loop

    /* ===== Epilogue ===== */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

heat3d_end:
/* ===== Constant data ===== */
.section .rodata
.align 8
.LC0:
    .long 0x00000000
    .long 0x3fc00000          /* 0.125 in double precision */

.section .text
.size heat3d, heat3d_end - heat3d
