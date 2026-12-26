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
    /* Allocate stack space for saving R8,R9,R10,R11,RAX,RDX in j-loop (6 slots = 48 bytes) */
    subq    $48, %rsp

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
    /* Save registers that we will reuse for row bases:
       R8 (i), R9 (j), R10 (src_im1 plane), R11 (src_i plane), RAX (src_ip1 plane), RDX (dst_i plane) */
    movq    %r8, 0(%rsp)
    movq    %r9, 8(%rsp)
    movq    %r10, 16(%rsp)
    movq    %r11, 24(%rsp)
    movq    %rax, 32(%rsp)
    movq    %rdx, 40(%rsp)

    /* Compute row base pointers for current j:
       row_i_base      = src_i_plane   + j_stride
       row_im1_base    = src_im1_plane + j_stride
       row_ip1_base    = src_ip1_plane + j_stride
       row_dst_base    = dst_i_plane   + j_stride
       row_jm1_base    = row_i_base - stride_j
       row_jp1_base    = row_i_base + stride_j
       We load plane pointers from stack slots (where we just saved them) into registers,
       then add RCX (j_stride) to get row bases. */
    movq    24(%rsp), %r8        /* src_i_plane   -> R8 */
    movq    16(%rsp), %r9        /* src_im1_plane -> R9 */
    movq    32(%rsp), %r10       /* src_ip1_plane -> R10 */
    movq    40(%rsp), %r11       /* dst_i_plane   -> R11 */
    addq    %rcx, %r8            /* row_i_base */
    addq    %rcx, %r9            /* row_im1_base */
    addq    %rcx, %r10           /* row_ip1_base */
    addq    %rcx, %r11           /* row_dst_base */
    movq    %r8, %rax
    subq    %r13, %rax           /* row_jm1_base = row_i_base - stride_j */
    movq    %r8, %rdx
    addq    %r13, %rdx           /* row_jp1_base = row_i_base + stride_j */

    /* Now row bases are in:
       R8 = row_i_base
       R9 = row_im1_base
       R10 = row_ip1_base
       R11 = row_dst_base
       RAX = row_jm1_base
       RDX = row_jp1_base */

    movq    $1, %rsi              /* RSI = k = 1 */

    /* ---------- Vectorized k loop (4 doubles per iteration) ---------- */
loop_k_vec:
    cmpq    %rbp, %rsi
    jg      loop_k_scalar         /* exit if k > vec_limit */

    /* Load center (row_i_base + k*8) */
    vmovupd (%r8,%rsi,8), %ymm2
    /* Load left (row_i_base + (k-1)*8) and add right (row_i_base + (k+1)*8) */
    vmovupd -8(%r8,%rsi,8), %ymm3
    vaddpd  8(%r8,%rsi,8), %ymm3, %ymm3
    /* Add j-1 (row_jm1_base + k*8) */
    vaddpd  (%rax,%rsi,8), %ymm3, %ymm3
    /* Add j+1 (row_jp1_base + k*8) */
    vaddpd  (%rdx,%rsi,8), %ymm3, %ymm3
    /* Add i-1 (row_im1_base + k*8) */
    vaddpd  (%r9,%rsi,8), %ymm3, %ymm3
    /* Add i+1 (row_ip1_base + k*8) */
    vaddpd  (%r10,%rsi,8), %ymm3, %ymm3

    /* Multiply neighbor sum by 0.125 (YMM0) */
    vmulpd  %ymm0, %ymm3, %ymm3
    /* Multiply center by 0.25 (YMM1) */
    vmulpd  %ymm1, %ymm2, %ymm2
    /* Result = center*0.25 + neighbor_sum*0.125 */
    vaddpd  %ymm3, %ymm2, %ymm2
    /* Store result to dst (row_dst_base + k*8) */
    vmovupd %ymm2, (%r11,%rsi,8)

    addq    $4, %rsi              /* k += 4 */
    jmp     loop_k_vec

    /* ---------- Scalar remainder k loop ---------- */
loop_k_scalar:
    cmpq    %rbx, %rsi
    jg      end_k_loop            /* exit if k > n_minus_2 */

    /* Same neighbor computation but scalar (XMM) */
    vmovsd  (%r8,%rsi,8), %xmm2
    vmovsd  -8(%r8,%rsi,8), %xmm3
    vaddsd  8(%r8,%rsi,8), %xmm3, %xmm3
    vaddsd  (%rax,%rsi,8), %xmm3, %xmm3
    vaddsd  (%rdx,%rsi,8), %xmm3, %xmm3
    vaddsd  (%r9,%rsi,8), %xmm3, %xmm3
    vaddsd  (%r10,%rsi,8), %xmm3, %xmm3

    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rsi,8)

    incq    %rsi                  /* k += 1 */
    jmp     loop_k_scalar

end_k_loop:
    /* Restore saved registers */
    movq    0(%rsp), %r8
    movq    8(%rsp), %r9
    movq    16(%rsp), %r10
    movq    24(%rsp), %r11
    movq    32(%rsp), %rax
    movq    40(%rsp), %rdx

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
    addq    $48, %rsp             /* deallocate temporary stack slots */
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
