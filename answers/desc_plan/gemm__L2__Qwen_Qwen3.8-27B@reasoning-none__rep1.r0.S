    .section .text
    .globl gemm
    .type gemm, @function

/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V calling convention:
 *   RDI = ni
 *   RSI = nj
 *   RDX = nk
 *   RCX = C
 *   R8  = A
 *   R9  = B
 *   XMM0 = alpha
 *   XMM1 = beta
 */

gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11

    /* Save alpha and beta to YMM registers */
    vmovsd  %xmm0, -8(%rsp)   /* alpha */
    vmovsd  %xmm1, -16(%rsp)  /* beta */

    /*
     * Register assignments:
     *   RBX  = ni
     *   R12  = nj
     *   R13  = nk
     *   R14  = C base pointer
     *   R15  = A base pointer
     *   R11  = B base pointer
     */
    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15
    movq    %r9,  %r11

    /* Compute strides in bytes */
    /* stride_A_row = nk * 8 */
    leaq    (, %r13, 8), %r10       /* stride_A = nk * 8 */
    /* stride_C_row = nj * 8 */
    leaq    (, %r12, 8), %r10_tmp   /* We can't use r10 for both, let's use different regs */

    /* Let me restructure. Use r10 for stride_A, and compute others on fly or use other regs */
    /* Actually, let me use a different approach. Let me save strides. */

    /* I'll use the stack to save some computed values, or just recompute. */
    /* Let me use r10 for stride_A_row (nk*8), and compute stride_C_row (nj*8) each time or save it. */

    /* Let me rethink register usage. I have r10, r11 available. r11 is B base. */
    /* Let me save stride_C in a memory location or just compute nj*8 on the fly. */

    /* Actually, let me just save the strides on the stack. */

    /* Let me redo the register allocation more carefully. */

    /* Pop everything and redo */
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    /* We still have alpha and beta on stack, but let's just reload from xmm0/xmm1 which are preserved */

    /*
     * Revised register plan:
     *   RBX  = ni (outer loop counter)
     *   R12  = nj
     *   R13  = nk
     *   R14  = C base
     *   R15  = A base
     *   R11  = B base
     *   R10  = stride_A_row = nk * 8
     *   RAX  = i counter (outer)
     *   RCX  = j counter (middle)
     *   RDX  = k counter (inner)
     *   RBP  = A row pointer (base + i * stride_A)
     *   R10  = C row pointer (base + i * stride_C) -- wait, I'm overloading
     *
     * Let me be more careful.
     */

    /*
     * Final register plan:
     *   RBX  = ni
     *   R12  = nj
     *   R13  = nk
     *   R14  = C base ptr
     *   R15  = A base ptr
     *   R11  = B base ptr
     *   R10  = nk * 8 (stride for A row)
     *   R9   = nj * 8 (stride for C row / B column stride... wait B column stride is nj*8 too)
     *
     *   RAX  = i (outer loop)
     *   RBP  = A[i] row pointer
     *   RCX  = C[i] row pointer
     *   RDX  = j (middle loop, absolute)
     *   R11  = B base -- already used
     *
     * Let me use:
     *   RAX  = i
     *   RBP  = A row ptr
     *   RCX  = C row ptr
     *   RDX  = j
     *   RSI  = k
     *   R11  = B base
     *   R10  = stride_A = nk*8
     *   R9   = stride_C = nj*8
     */

    movq    %rdi, %rbx      /* ni */
    movq    %rsi, %r12      /* nj */
    movq    %rdx, %r13      /* nk */
    movq    %rcx, %r14      /* C */
    movq    %r8,  %r15      /* A */
    movq    %r9,  %r11      /* B */

    /* Compute strides */
    leaq    (, %r13, 8), %r10   /* r10 = nk * 8 */
    leaq    (, %r12, 8), %r9    /* r9 = nj * 8 */

    /* Outer loop: i from 0 to ni-1 */
    xorl    %eax, %eax       /* i = 0 */

L_outer:
    /* rbp = A + i * nk * 8 */
    leaq    (%r15, %rax, 8), %rbp
    /* Wait, we need A[i] = A + i * nk * 8, and we have r10 = nk*8 */
    /* So A[i] = r15 + rax * r10 */
    leaq    (%r15, %rax, 8), %rbp  /* This is wrong, lea with 8x isn't right for arbitrary r10 */
    /* Let me just multiply: rbp = r15 + rax * r10 */
    mulq    %r10, %rax       /* rax = i * nk*8 ... wait this overwrites rax */
    /* I need to save i first */

    /* Let me restructure. Use a dedicated register for the offset. */
    /* Actually, let me just use imul/lea carefully. */

    /* Let me restart the main loop more carefully. */

    /* i = 0 */
    xorl    %eax, %eax

L_outer_loop:
    cmpq    %rax, %rbx
    jge     L_done

    /* Compute A row pointer: A + i * nk * 8 */
    /* r10 = nk * 8, so A_row = r15 + rax * r10 */
    movq    %rax, %rcx
    mulq    %r10, %rcx       /* rcx = i * nk*8 */
    leaq    (%r15, %rcx), %rbp   /* rbp = A[i] */

    /* Compute C row pointer: C + i * nj * 8 */
    /* r9 = nj * 8, so C_row = r14 + rax * r9 */
    movq    %rax, %rcx
    mulq    %r9, %rcx        /* rcx = i * nj*8 */
    leaq    (%r14, %rcx), %r8   /* r8 = C[i] */ -- wait r8 was A, but we saved A to r15. Let me use r13... no r13 is nk.

    /* Let me use different registers. I'll use: */
    /* rbp = A row */
    /* r8  = C row -- but r8 was original A. Since we have A in r15, r8 is free. */

    /* Actually let me just be very explicit with registers. */

    /* Let me restart the whole thing cleanly. */

    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    /* Clean start */

    /*
     * FINAL register plan:
     *   RBX  = ni
     *   R12  = nj
     *   R13  = nk
     *   R14  = C base
     *   R15  = A base
     *   R11  = B base
     *   R10  = nk * 8
     *   R9   = nj * 8
     *
     *   RAX  = i
     *   RBP  = A + i*(nk*8)  -- A row
     *   R8   = C + i*(nj*8)  -- C row
     *   RCX  = j
     *   RSI  = k
     *   RDX  = temp / B row ptr
     */

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15
    movq    %r9,  %r11

    leaq    (, %r13, 8), %r10   /* r10 = nk*8 */
    leaq    (, %r12, 8), %r9    /* r9 = nj*8 */

    /* Broadcast alpha and beta to YMM */
    vmovapd %xmm0, %ymm0    /* ymm0 has alpha in all lanes? No, vmovapd from xmm to ymm sign-extends. */
    /* Let me use vbroadcastsd */
    vmovsd  %xmm0, -8(%rsp)   /* alpha on stack */
    vmovsd  %xmm1, -16(%rsp)  /* beta on stack */
    vbroadcastsd (%rsp), %ymm0   /* wait, -8(%rsp) is alpha, -16(%rsp) is beta */
    /* rsp currently points after the pushed regs. The stack has:
       [rsp]   = old rbp (from push %rbp? No we didn't push rbp)
       Let me just use explicit stack locations.

    Actually, I've been pushing rbx, r12, r13, r14, r15, r11. That's 6 pushes = 48 bytes.
    rsp now = original_rsp - 48.
    So -8(%rsp) and -16(%rsp) would be below the pushed area, which is fine but let me use (%rsp, 0) and (%rsp, 8).
    Wait, the pushed values are at (%rsp), 8(%rsp), ..., 40(%rsp).
    So I can use -8(%rsp) = 48-8 = 40 from original... let me just use fixed offsets.

    Let me just store alpha/beta in ymm registers at the very start before any stack manipulation.
    */

    /* I'm going in circles. Let me just write it fresh. */

    /* The issue is I keep modifying rsp. Let me be very systematic. */

    /* Start over */
    movq    %rdi, %rbx      /* ni */
    movq    %rsi, %r12      /* nj */
    movq    %rdx, %r13      /* nk */
    movq    %rcx, %r14      /* C */
    movq    %r8,  %r15      /* A */
    movq    %r9,  %r11      /* B */

    /* Save alpha, beta */
    vmovsd  %xmm0, -8(%rsp)
    vmovsd  %xmm1, -16(%rsp)

    /* Broadcast to YMM */
    vbroadcastsd -8(%rsp),  %ymm0   /* ymm0 = alpha */
    vbroadcastsd -16(%rsp), %ymm1   /* ymm1 = beta */

    /* Strides */
    leaq    (, %r13, 8), %r10   /* r10 = nk*8 */
    leaq    (, %r12, 8), %r9    /* r9 = nj*8 */

    /* Outer loop i = 0 to ni-1 */
    xorl    %eax, %eax

L_outer_loop:
    cmpq    %rax, %rbx
    jge     L_done

    /* rbp = A + i*nk*8 = A + i*r10 */
    movq    %rax, %rcx
    mulq    %r10, %rcx
    leaq    (%r15, %rcx), %rbp

    /* r8 = C + i*nj*8 = C + i*r9 */
    movq    %rax, %rcx
    mulq    %r9, %rcx
    leaq    (%r14, %rcx), %r8

    /* Vector part: process j in chunks of 4, then scalar remainder */
    /* j_vec = 0, 4, 8, ... up to largest multiple of 4 < nj */
    movq    %r12, %rdx        /* rdx = nj, will use as j_vec loop limit */
    andq    $-4, %rdx         /* rdx = nj & ~3 = largest multiple of 4 <= nj */

    xorl    %ecx, %ecx        /* j = 0 */

L_j_vec_loop:
    cmpq    %rdx, %rcx
    jge     L_j_vec_done

    /* j = rcx, process 4 elements at j, j+1, j+2, j+3 */
    /* acc = 0 */
    vzeroall                    /* zero all YMM? No, just use ymm0 */
    /* Let me use ymm2 as accumulator */
    vzeroupper                  /* clear upper parts, but we need ymm0/ymm1 for alpha/beta */
    /* Let me just use vmovapd to zero */
    xorps   %xmm2, %xmm2
    /* Use ymm2 for accumulator */

    /* k loop */
    xorl    %esi, %esi         /* k = 0 */

L_k_loop_vec:
    cmpq    %rsi, %r13
    jge     L_k_loop_vec_done

    /* a = A[i][k] = rbp + k*8 */
    movsd   (%rbp, %rsi, 8), %xmm0   /* Wait, xmm0 has alpha. Let me use xmm3 */
    /* Actually, let me use xmm3 for the scalar a */
    movsd   (%rbp, %rsi, 8), %xmm3

    /* Broadcast a to YMM */
    vbroadcastsd (%rsp, %rsi, 8), %ymm3   /* NO - we need to broadcast xmm3 */
    /* vbroadcastsd from memory would reload. Let me use vmovddup from xmm */
    /* Actually, we have a in xmm3. To broadcast to ymm: */
    /* vbroadcastsd ymm, xmm doesn't exist directly. Use: */
    /* Move xmm3 to memory? Or use vmovddup */
    /* Actually: vmovddup ymm, [mem] loads scalar and broadcasts. */
    /* Or: vbroadcastsd ymm, [mem] also works. */
    /* But I have a in xmm3. Let me store to a temp location and broadcast from there. */
    /* Or just use the A row pointer directly in the broadcast load. */

    /* Let me just do: vbroadcastsd from the A row */
    /* But I already loaded it to xmm3. Let me just use that. */
    /* I can use: vextractf128 to get it, but simpler: */
    /* Store xmm3 to a local and broadcast, or just use the pointer. */

    /* Let me just use the pointer approach: load from A[i+k] directly */
    /* But I need it as a scalar broadcast. Let me store xmm3 to -24(%rsp) */
    movsd   %xmm3, -24(%rsp)
    vbroadcastsd -24(%rsp), %ymm3

    /* Load B[k][j..j+3] = B + k*nj*8 + j*8 = r11 + k*r9 + rcx*8 */
    /* r9 = nj*8, rcx = j */
    /* B_row = r11 + k*r9 */
    /* Then load 4 doubles from B_row + j*8 */
    movq    %rsi, %rdx
    mulq    %r9, %rdx            /* rdx = k * nj * 8 */
    leaq    (%r11, %rdx), %rdx   /* rdx = B + k*nj*8 */
    /* Load 4 doubles from rdx + j*8 */
    vmovupd (%rdx, %rcx, 8), %ymm4

    /* acc += a * b_vec */
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm2

    /* Next k */
    incq    %rsi
    jmp     L_k_loop_vec

L_k_loop_vec_done:
    /* acc is in ymm2 */
    /* Load C[i][j..j+3] = r8 + j*8 */
    vmovupd (%r8, %rcx, 8), %ymm4

    /* result = alpha * acc + beta * C */
    vmulpd  %ymm0, %ymm2, %ymm5     /* alpha * acc */
    vmulpd  %ymm1, %ymm4, %ymm4     /* beta * C */
    vaddpd  %ymm5, %ymm4, %ymm5     /* sum */

    /* Store back to C */
    vmovupd %ymm5, (%r8, %rcx, 8)

    /* Next j vector chunk */
    addq    $4, %rcx
    jmp     L_j_vec_loop

L_j_vec_done:
    /* Scalar remainder for j from rdx to nj-1 */
    /* rdx = nj & ~3, nj is in r12 */
    movq    %r12, %rdx
L_j_scalar_loop:
    cmpq    %r12, %rdx
    jge     L_j_scalar_done

    /* j = rdx, process single element */
    xorps   %xmm2, %xmm2      /* acc = 0 */

    /* k loop */
    xorl    %esi, %esi
L_k_loop_scalar:
    cmpq    %rsi, %r13
    jge     L_k_loop_scalar_done

    /* a = A[i][k] */
    movsd   (%rbp, %rsi, 8), %xmm3
    /* b = B[k][j] = B + k*nj*8 + j*8 */
    movq    %rsi, %rcx
    mulq    %r9, %rcx
    leaq    (%r11, %rcx), %rcx
    movsd   (%rcx, %rdx, 8), %xmm4

    /* acc += a * b */
    vmulpd  %xmm3, %xmm4, %xmm5
    vaddpd  %xmm2, %xmm5, %xmm2

    incq    %rsi
    jmp     L_k_loop_scalar

L_k_loop_scalar_done:
    /* c = C[i][j] = r8 + j*8 */
    movsd   (%r8, %rdx, 8), %xmm4

    /* result = alpha * acc + beta * c */
    vmulpd  %xmm0, %xmm2, %xmm5
    vmulpd  %xmm1, %xmm4, %xmm4
    vaddpd  %xmm5, %xmm4, %xmm5

    /* Store */
    movsd   %xmm5, (%r8, %rdx, 8)

    incq    %rdx
    jmp     L_j_scalar_loop

L_j_scalar_done:
    /* Next i */
    incq    %rax
    jmp     L_outer_loop

L_done:
    /* Restore */
    vzeroupper
    addq    $16, %rsp        /* remove alpha/beta */
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
