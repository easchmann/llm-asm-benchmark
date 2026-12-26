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

    /* Arguments (System V AMD64 ABI):
       RDI = tsteps, RSI = n, RDX = A, RCX = B */

    /* Move base pointers to callee-saved registers */
    movq    %rdx, %r14            /* r14 = src_base (A) */
    movq    %rcx, %r15            /* r15 = dst_base (B) */

    /* Precompute constants */
    movq    %rsi, %rbx            /* rbx = n */
    subq    $2, %rbx              /* rbx = n_minus_2 = n - 2 */

    movq    %rsi, %r13            /* r13 = n */
    shlq    $3, %r13              /* r13 = stride_j = n * 8 */

    movq    %r13, %r12
    imulq   %rsi, %r12            /* r12 = stride_i = stride_j * n = n*n*8 */

    movq    %rbx, %rbp
    subq    $3, %rbp              /* rbp = vec_limit = n_minus_2 - 3 */

    /* Broadcast constants 0.125 and 0.25 to YMM0 and YMM1 */
    vmovsd  c_0_125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd  c_0_25(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Total sweeps = 2 * tsteps */
    shlq    $1, %rdi              /* rdi = sweeps counter */

    /* ========== Main sweep loop ========== */
sweep_loop:
    /* Initialize plane pointers for i = 1 */
    movq    %r14, %r10
    addq    %r12, %r10            /* r10 = src_i_plane = src_base + stride_i */
    movq    %r15, %r11
    addq    %r12, %r11            /* r11 = dst_i_plane = dst_base + stride_i */
    movq    $1, %r8               /* r8 = i = 1 */

    /* ---------- i loop ---------- */
loop_i:
    /* Initialize row pointers for j = 1 */
    leaq    (%r10,%r13), %rax     /* rax = row_i = src_i_plane + stride_j */
    leaq    (%r11,%r13), %rcx     /* rcx = row_dst = dst_i_plane + stride_j */
    movq    $1, %r9               /* r9 = j = 1 */

    /* ---------- j loop ---------- */
loop_j:
    movq    $1, %rsi              /* rsi = k = 1 */

    /* ---------- Vectorized k loop (4 doubles per iteration) ---------- */
loop_k_vec:
    cmpq    %rbp, %rsi
    jg      loop_k_scalar         /* exit if k > vec_limit */

    /* Load center */
    vmovupd (%rax,%rsi,8), %ymm2
    /* Load left and accumulate right */
    vmovupd -8(%rax,%rsi,8), %ymm3
    vaddpd  8(%rax,%rsi,8), %ymm3, %ymm3
    /* j-1 */
    leaq    (%rax,%r13,1), %rdx   /* rdx = rax + stride_j (temporarily) */
    subq    %r13, %rdx            /* rdx = rax - stride_j */
    vaddpd  (%rdx,%rsi,8), %ymm3, %ymm3
    /* j+1 */
    addq    %r13, %rdx            /* rdx = rax */
    addq    %r13, %rdx            /* rdx = rax + stride_j */
    vaddpd  (%rdx,%rsi,8), %ymm3, %ymm3
    /* i-1 */
    leaq    (%rax,%r12,1), %rdx
    subq    %r12, %rdx            /* rdx = rax - stride_i */
    vaddpd  (%rdx,%rsi,8), %ymm3, %ymm3
    /* i+1 */
    addq    %r12, %rdx            /* rdx = rax */
    addq    %r12, %rdx            /* rdx = rax + stride_i */
    vaddpd  (%rdx,%rsi,8), %ymm3, %ymm3

    /* Multiply neighbor sum by 0.125 */
    vmulpd  %ymm0, %ymm3, %ymm3
    /* Multiply center by 0.25 */
    vmulpd  %ymm1, %ymm2, %ymm2
    /* Result = center*0.25 + neighbor_sum*0.125 */
    vaddpd  %ymm3, %ymm2, %ymm2
    /* Store result */
    vmovupd %ymm2, (%rcx,%rsi,8)

    addq    $4, %rsi              /* k += 4 */
    jmp     loop_k_vec

    /* ---------- Scalar remainder k loop ---------- */
loop_k_scalar:
    cmpq    %rbx, %rsi
    jg      end_k_loop            /* exit if k > n_minus_2 */

    /* Load center */
    vmovsd  (%rax,%rsi,8), %xmm2
    /* Load left and accumulate right */
    vmovsd  -8(%rax,%rsi,8), %xmm3
    vaddsd  8(%rax,%rsi,8), %xmm3, %xmm3
    /* j-1 */
    leaq    (%rax,%r13,1), %rdx
    subq    %r13, %rdx
    vaddsd  (%rdx,%rsi,8), %xmm3, %xmm3
    /* j+1 */
    addq    %r13, %rdx
    addq    %r13, %rdx
    vaddsd  (%rdx,%rsi,8), %xmm3, %xmm3
    /* i-1 */
    leaq    (%rax,%r12,1), %rdx
    subq    %r12, %rdx
    vaddsd  (%rdx,%rsi,8), %xmm3, %xmm3
    /* i+1 */
    addq    %r12, %rdx
    addq    %r12, %rdx
    vaddsd  (%rdx,%rsi,8), %xmm3, %xmm3

    /* Multiply neighbor sum by 0.125 */
    vmulsd  %xmm0, %xmm3, %xmm3
    /* Multiply center by 0.25 */
    vmulsd  %xmm1, %xmm2, %xmm2
    /* Result */
    vaddsd  %xmm3, %xmm2, %xmm2
    /* Store result */
    vmovsd  %xmm2, (%rcx,%rsi,8)

    incq    %rsi                  /* k += 1 */
    jmp     loop_k_scalar

end_k_loop:
    /* Advance to next j */
    addq    %r13, %rax            /* row_i += stride_j */
    addq    %r13, %rcx            /* row_dst += stride_j */
    incq    %r9
    cmpq    %rbx, %r9
    jle     loop_j

    /* Advance to next i */
    addq    %r12, %r10            /* src_i_plane += stride_i */
    addq    %r12, %r11            /* dst_i_plane += stride_i */
    incq    %r8
    cmpq    %rbx, %r8
    jle     loop_i

    /* End of sweep: swap source and destination bases */
    xchgq   %r14, %r15
    decq    %rdi
    jnz     sweep_loop

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
c_0_125: .double 0.125
c_0_25:  .double 0.25
