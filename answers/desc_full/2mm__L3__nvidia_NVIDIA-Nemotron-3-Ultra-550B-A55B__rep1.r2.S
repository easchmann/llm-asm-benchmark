.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* System V AMD64 ABI arguments:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl
       xmm0 = alpha, xmm1 = beta
       r8 = tmp, r9 = A
       Stack (after 6 pushes = 48 bytes): 56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D */

    /* Move size arguments to callee-saved registers */
    movq    %rdi, %r13        /* ni */
    movq    %rsi, %r14        /* nj */
    movq    %rdx, %r15        /* nk */
    movq    %rcx, %r12        /* nl */

    /* Load B, C, D from stack */
    movq    56(%rsp), %r9     /* B */
    movq    64(%rsp), %r10    /* C */
    movq    72(%rsp), %rbx    /* D */

    /* tmp in %r8, A in %r9? Wait, A is in r9 per ABI, but we just loaded B into r9.
       Actually ABI: r8 = tmp, r9 = A. Stack: B, C, D.
       So we must save A before overwriting r9. Let's fix: */
    movq    %r9, %r8          /* A base -> r8 (caller-saved) */
    movq    56(%rsp), %r9     /* B base -> r9 */
    movq    64(%rsp), %r10    /* C base -> r10 */
    movq    72(%rsp), %rbx    /* D base -> rbx */
    movq    %r8, %rbp         /* tmp base -> rbp (callee-saved) */
    /* Now: r8=A, r9=B, r10=C, rbx=D, rbp=tmp, r12=nl, r13=ni, r14=nj, r15=nk */

    /* Broadcast alpha and beta */
    vbroadcastsd %xmm0, %ymm4     /* ymm4 = alpha */
    vbroadcastsd %xmm1, %ymm5     /* ymm5 = beta  */

    /* ------------------------------------------------------------
     * Step 0: Zero tmp (ni x nj)
     * ------------------------------------------------------------ */
    movq    %r13, %rax
    imulq   %r14, %rax            /* rax = ni * nj */
    testq   %rax, %rax
    jz      .first_matmul

    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 0 */
    movq    %rbp, %rsi            /* rsi = tmp base */
    movq    %rax, %rcx
    shrq    $2, %rcx              /* rcx = element_count / 4 */
    jz      .zero_scalar
.zero_vec:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .zero_vec
.zero_scalar:
    andq    $3, %rax
    jz      .first_matmul
    movq    %rax, %rcx
.zero_scalar_loop:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .zero_scalar_loop

    /* ------------------------------------------------------------
     * Step 1: tmp = alpha * A * B
     * Outer product: for i, for k, tmp[i,:] += alpha*A[i,k] * B[k,:]
     * ------------------------------------------------------------ */
.first_matmul:
    movq    %r8, %rsi             /* rsi = A_i = A base */
    movq    %rbp, %rdi            /* rdi = tmp_i = tmp base */
    xorq    %rax, %rax            /* i = 0 */
    lea     (,%r15,8), %r11       /* r11 = stride_A = nk*8 */
    lea     (,%r14,8), %rdx       /* rdx = stride_B = stride_tmp = nj*8 */

.i_loop:
    cmpq    %r13, %rax
    jge     .second_matmul

    movq    %r9, %r8              /* r8 = B_k = B base */
    xorq    %rcx, %rcx            /* k = 0 */
.k_loop:
    cmpq    %r15, %rcx
    jge     .next_i

    vmovsd  (%rsi), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6   /* ymm6 = alpha * A[i,k] */

    xorq    %r10, %r10            /* j byte offset = 0 (r10 is C base, free here) */
.j_loop:
    cmpq    %rdx, %r10
    jge     .j_remainder

    vmovupd (%r8,%r10), %ymm7     /* load B[k, j:j+3] */
    vmulpd  %ymm6, %ymm7, %ymm7
    vmovupd (%rdi,%r10), %ymm8
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, (%rdi,%r10)
    addq    $32, %r10
    jmp     .j_loop

.j_remainder:
    /* Handle remaining j (nj % 4) */
    movq    %rdx, %r9
    subq    %r10, %r9
    shrq    $3, %r9               /* remaining element count */
    testq   %r9, %r9
    jz      .next_k
.scalar_j_loop:
    vmovsd  (%r8,%r10), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  (%rdi,%r10), %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi,%r10)
    addq    $8, %r10
    decq    %r9
    jnz     .scalar_j_loop

.next_k:
    addq    $8, %rsi              /* A_ik += 8 */
    addq    %rdx, %r8             /* B_k += stride_B */
    incq    %rcx
    jmp     .k_loop

.next_i:
    addq    %r11, %rsi            /* A_i += stride_A */
    addq    %rdx, %rdi            /* tmp_i += stride_tmp */
    incq    %rax
    jmp     .i_loop

    /* ------------------------------------------------------------
     * Step 2: D = beta*D + tmp*C
     * For each i, D[i,:] = beta*D[i,:] + sum_j tmp[i,j]*C[j,:]
     * Vectorize over l (columns) with ymm (4 doubles).
     * ------------------------------------------------------------ */
.second_matmul:
    /* stride_C = stride_D = nl*8 */
    lea     (,%r12,8), %r11       /* r11 = stride_C = stride_D */

    /* Precompute nvec = nl/4, nrem = nl%4 */
    movq    %r12, %r15
    shrq    $2, %r15              /* r15 = nvec (constant) */
    movq    %r12, %r14
    andq    $3, %r14              /* r14 = nrem (constant) */

    xorq    %rax, %rax            /* i = 0 */
.i_loop2:
    cmpq    %r13, %rax
    jge     .done

    movq    %rbx, %rsi            /* rsi = D_i = D base */
    movq    %rbp, %rdi            /* rdi = tmp_i = tmp base */

    /* Vector loop over l (4 elements at a time) */
    testq   %r15, %r15
    jz      .scalar_l_loop
    movq    %r15, %rcx            /* rcx = nvec counter */
    xorq    %r8, %r8              /* r8 = l byte offset */
.vec_l_loop:
    vmovupd (%rsi,%r8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0   /* ymm0 = beta * D[i, l_vec] */

    movq    %r10, %r9             /* r9 = C_j = C base */
    xorq    %r12, %r12            /* r12 = j byte offset */
.j_loop2_vec:
    cmpq    %rdx, %r12            /* rdx = stride_tmp = nj*8 */
    jge     .j_loop2_vec_end

    vmovsd  (%rdi,%r12), %xmm6
    vbroadcastsd %xmm6, %ymm6     /* ymm6 = tmp[i,j] */
    vmovupd (%r9,%r8), %ymm7      /* load C[j, l_vec] */
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0

    addq    %r11, %r9             /* C_j += stride_C */
    addq    $8, %r12
    jmp     .j_loop2_vec
.j_loop2_vec_end:
    vmovupd %ymm0, (%rsi,%r8)
    addq    $32, %r8
    decq    %rcx
    jnz     .vec_l_loop

    /* Scalar loop for remaining l (nl % 4) */
.scalar_l_loop:
    testq   %r14, %r14
    jz      .next_i2
    movq    %r14, %rcx            /* rcx = nrem counter */
.scalar_l_loop_one:
    vmovsd  (%rsi,%r8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0   /* beta * D[i,l] */

    movq    %r10, %r9             /* r9 = C_j = C base */
    xorq    %r12, %r12            /* r12 = j byte offset */
.scalar_j_loop2:
    cmpq    %rdx, %r12
    jge     .scalar_j_loop2_end

    vmovsd  (%rdi,%r12), %xmm6
    vmulsd  (%r9,%r8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0

    addq    %r11, %r9
    addq    $8, %r12
    jmp     .scalar_j_loop2
.scalar_j_loop2_end:
    vmovsd  %xmm0, (%rsi,%r8)
    addq    $8, %r8
    decq    %rcx
    jnz     .scalar_l_loop_one

.next_i2:
    addq    %r11, %rsi            /* D_i += stride_D */
    addq    %rdx, %rdi            /* tmp_i += stride_tmp */
    incq    %rax
    jmp     .i_loop2

.done:
    vzeroupper
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
