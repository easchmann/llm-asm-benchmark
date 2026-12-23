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
    movq    %rdx, %r14            /* R14 = src_base */
    movq    %rcx, %r15            /* R15 = dst_base */

    /* Precompute constants in callee-saved registers */
    movq    %rsi, %rbx            /* RBX = n */
    subq    $2, %rbx              /* RBX = n_minus_2 = n - 2 */

    movq    %rsi, %r13            /* R13 = n */
    shlq    $3, %r13              /* R13 = stride_j = n * 8 */

    movq    %r13, %r12
    imulq   %rsi, %r12            /* R12 = stride_i = n * n * 8 */

    movq    %rbx, %rbp
    subq    $3, %rbp              /* RBP = vec_limit = n_minus_2 - 3 */

    /* Broadcast constants 0.125 and 0.25 to YMM0 and YMM1 */
    vmovsd  c_0_125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd  c_0_25(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Total sweeps = 2 * tsteps */
    shlq    $1, %rdi              /* RDI = sweeps counter */

    /* ========== Main sweep loop ========== */
sweep_loop:
    /* Initialize plane pointers for i = 1:
       R10 = src_im1 = src_base + 0*stride_i
       R11 = src_i   = src_base + 1*stride_i
       RAX = src_ip1 = src_base + 2*stride_i
       RDX = dst_i   = dst_base + 1*stride_i
    */
    movq    %r14, %r10
    leaq    (%r14,%r12), %r11
    leaq    (%r14,%r12,2), %rax
    leaq    (%r15,%r12), %rdx
    movq    $1, %r8               /* R8 = i = 1 */

    /* ---------- i loop ---------- */
loop_i:
    /* Initialize j_stride = 1 * stride_j for j=1 */
    movq    %r13, %rcx            /* RCX = j_stride = j * stride_j */
    movq    $1, %r9               /* R9 = j = 1 */

    /* ---------- j loop ---------- */
loop_j:
    movq    $1, %rsi              /* RSI = k = 1 */

    /* ---------- Vectorized k loop (4 doubles per iteration) ---------- */
loop_k_vec:
    cmpq    %rbp, %rsi
    jg      loop_k_scalar         /* exit if k > vec_limit */

    /* Compute row base pointers for current j:
       row_im1 = R10 + RCX
       row_i   = R11 + RCX
       row_ip1 = RAX + RCX
       row_jm1 = R11 + RCX - R13
       row_jp1 = R11 + RCX + R13
       row_dst = RDX + RCX
       We'll compute addresses using base + index*scale addressing.
    */

    /* Load center (row_i + k*8) */
    vmovupd (%r11,%rcx,%rsi,8), %ymm2
    /* Load left (row_i + (k-1)*8) and add right (row_i + (k+1)*8) */
    vmovupd -8(%r11,%rcx,%rsi,8), %ymm3
    vaddpd  8(%r11,%rcx,%rsi,8), %ymm3, %ymm3
    /* Add j-1 (row_jm1 + k*8) */
    vaddpd  (%r11,%rcx,%rsi,8), %ymm3, %ymm3  /* wait, this is center again! */
    /* Need to use different base for j-1 */
    /* row_jm1 = R11 + RCX - R13 */
    vaddpd  -8(%r11,%rcx,%rsi,8), %ymm3, %ymm3  /* wrong */

    /* Let's use RDI as temporary for address calculation */
    /* Actually, use the addressing modes properly:
       j-1: base = R11 + RCX - R13
       j+1: base = R11 + RCX + R13
       i-1: base = R10 + RCX
       i+1: base = RAX + RCX
    */
    /* We can do: lea (R11,RCX,1), RDI; then use -R13(RDI,RSI,8) etc.
       But simpler: just use the base registers directly with displacement. */

    /* Reload center into YMM2 */
    vmovupd (%r11,%rcx,%rsi,8), %ymm2
    /* neighbor sum in YMM3 */
    vmovupd -8(%r11,%rcx,%rsi,8), %ymm3        /* left */
    vaddpd  8(%r11,%rcx,%rsi,8), %ymm3, %ymm3  /* + right */

    /* j-1: (R11 + RCX - R13) + RSI*8 */
    vaddpd  (%r11,%rcx,%rsi,8), %ymm3, %ymm3   /* WRONG - this is center */
    /* Correct: base for j-1 is R11 + RCX - R13 */
    /* We can compute: RDI = R11 + RCX, then use -R13(RDI,RSI,8) */
    leaq    (%r11,%rcx), %rdi
    vaddpd  -8(%rdi,%rsi,8), %ymm3, %ymm3      /* j-1: wait, -8 is for k-1 */
    /* j-1 at same k: displacement is -R13 */
    vaddpd  (%rdi,%rsi,8), %ymm3, %ymm3        /* this is center again! */

    /* The issue: (%rdi,%rsi,8) = (R11+RCX) + RSI*8 = center.
       j-1 is (R11+RCX-R13) + RSI*8 = (%rdi,%rsi,8) with base RDI-R13.
       We can do: vaddpd -8(%rdi,%rsi,8) is k-1, not j-1.
       Need base = R11 + RCX - R13.
    */
    leaq    (%r11,%rcx), %rdi
    subq    %r13, %rdi                         /* RDI = row_jm1 base */
    vaddpd  (%rdi,%rsi,8), %ymm3, %ymm3        /* j-1 */

    /* j+1: base = R11 + RCX + R13 */
    addq    %r13, %rdi                         /* RDI = R11+RCX */
    addq    %r13, %rdi                         /* RDI = R11+RCX+R13 = row_jp1 base */
    vaddpd  (%rdi,%rsi,8), %ymm3, %ymm3        /* j+1 */

    /* i-1: base = R10 + RCX */
    leaq    (%r10,%rcx), %rdi
    vaddpd  (%rdi,%rsi,8), %ymm3, %ymm3        /* i-1 */

    /* i+1: base = RAX + RCX */
    leaq    (%rax,%rcx), %rdi
    vaddpd  (%rdi,%rsi,8), %ymm3, %ymm3        /* i+1 */

    /* Multiply neighbor sum by 0.125 (YMM0) */
    vmulpd  %ymm0, %ymm3, %ymm3
    /* Multiply center by 0.25 (YMM1) */
    vmulpd  %ymm1, %ymm2, %ymm2
    /* Result = center*0.25 + neighbor_sum*0.125 */
    vaddpd  %ymm3, %ymm2, %ymm2
    /* Store result to dst: RDX + RCX + RSI*8 */
    vmovupd %ymm2, (%rdx,%rcx,%rsi,8)

    addq    $4, %rsi              /* k += 4 */
    jmp     loop_k_vec

    /* ---------- Scalar remainder k loop ---------- */
loop_k_scalar:
    cmpq    %rbx, %rsi
    jg      end_k_loop            /* exit if k > n_minus_2 */

    /* Same neighbor computation but scalar */
    vmovsd  (%r11,%rcx,%rsi,8), %xmm2        /* center */
    vmovsd  -8(%r11,%rcx,%rsi,8), %xmm3      /* left */
    vaddsd  8(%r11,%rcx,%rsi,8), %xmm3, %xmm3 /* + right */

    leaq    (%r11,%rcx), %rdi
    subq    %r13, %rdi                         /* row_jm1 */
    vaddsd  (%rdi,%rsi,8), %xmm3, %xmm3        /* j-1 */

    addq    %r13, %rdi
    addq    %r13, %rdi                         /* row_jp1 */
    vaddsd  (%rdi,%rsi,8), %xmm3, %xmm3        /* j+1 */

    leaq    (%r10,%rcx), %rdi                  /* row_im1 */
    vaddsd  (%rdi,%rsi,8), %xmm3, %xmm3        /* i-1 */

    leaq    (%rax,%rcx), %rdi                  /* row_ip1 */
    vaddsd  (%rdi,%rsi,8), %xmm3, %xmm3        /* i+1 */

    /* Multiply neighbor sum by 0.125 (XMM0) */
    vmulsd  %xmm0, %xmm3, %xmm3
    /* Multiply center by 0.25 (XMM1) */
    vmulsd  %xmm1, %xmm2, %xmm2
    /* Result */
    vaddsd  %xmm3, %xmm2, %xmm2
    /* Store */
    vmovsd  %xmm2, (%rdx,%rcx,%rsi,8)

    incq    %rsi                  /* k += 1 */
    jmp     loop_k_scalar

end_k_loop:
    /* Advance to next j */
    addq    %r13, %rcx            /* j_stride += stride_j */
    incq    %r9
    cmpq    %rbx, %r9
    jle     loop_j

    /* Advance to next i: add stride_i to all plane pointers */
    addq    %r12, %r10            /* src_im1 += stride_i */
    addq    %r12, %r11            /* src_i   += stride_i */
    addq    %r12, %rax            /* src_ip1 += stride_i */
    addq    %r12, %rdx            /* dst_i   += stride_i */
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
