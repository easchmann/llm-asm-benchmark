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

    /* Arguments (System V AMD64 ABI):
       rdi = ni, rsi = nj, rdx = nk, rcx = nl
       xmm0 = alpha, xmm1 = beta
       r8 = tmp, r9 = A
       Stack (after 6 pushes): 56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D */

    /* Move size arguments to callee-saved registers */
    movq    %rdi, %r13        /* ni */
    movq    %rsi, %r14        /* nj */
    movq    %rdx, %r15        /* nk */
    movq    %rcx, %r12        /* nl */

    /* Load B, C, D from stack */
    movq    56(%rsp), %r10    /* B */
    movq    64(%rsp), %r11    /* C */
    movq    72(%rsp), %rbx    /* D */

    /* tmp in %r8, A in %r9 */

    /* Broadcast alpha and beta to vector registers */
    vbroadcastsd %xmm0, %ymm4     /* ymm4 = alpha */
    vbroadcastsd %xmm1, %ymm5     /* ymm5 = beta  */

    /* Precompute strides (in bytes) */
    movq    %r15, %rbp
    shlq    $3, %rbp              /* rbp = stride_A = nk*8 */
    movq    %r14, %rdx
    shlq    $3, %rdx              /* rdx = stride_B = stride_tmp = nj*8 */

    /* ------------------------------------------------------------
     * Step 0: Zero tmp (ni x nj)
     * ------------------------------------------------------------ */
    movq    %r13, %rax
    imulq   %r14, %rax            /* rax = ni * nj */
    testq   %rax, %rax
    jz      .first_matmul         /* sizes >=1, but be safe */

    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 0 */
    movq    %r8, %rsi             /* rsi = tmp base */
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
    movq    %r9, %rsi             /* rsi = A_i = A */
    movq    %r8, %rdi             /* rdi = tmp_i = tmp */
    xorq    %rax, %rax            /* i = 0 */
.i_loop:
    cmpq    %r13, %rax
    jge     .second_matmul

    movq    %rsi, %r9             /* r9 = A_ik = A_i */
    movq    %r10, %r11            /* r11 = B_k = B */
    xorq    %rcx, %rcx            /* k = 0 */
.k_loop:
    cmpq    %r15, %rcx
    jge     .next_i

    vmovsd  (%r9), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6   /* ymm6 = alpha * A[i,k] */

    xorq    %r8, %r8              /* j byte offset = 0 */
.j_loop:
    cmpq    %rdx, %r8             /* rdx = stride_B = nj*8 */
    jge     .j_remainder

    vmovupd (%r11,%r8), %ymm7     /* load B[k, j:j+3] */
    vmulpd  %ymm6, %ymm7, %ymm7   /* ymm7 = alpha*A[i,k]*B[k,j:j+3] */
    vmovupd (%rdi,%r8), %ymm8     /* load tmp[i, j:j+3] */
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, (%rdi,%r8)     /* store tmp[i, j:j+3] */
    addq    $32, %r8
    jmp     .j_loop

.j_remainder:
    /* Handle remaining j (nj % 4) */
    movq    %rdx, %rax
    subq    %r8, %rax
    shrq    $3, %rax              /* remaining element count */
    testq   %rax, %rax
    jz      .next_k
    movq    %rax, %r9             /* reuse r9 as counter */
.scalar_j_loop:
    vmovsd  (%r11,%r8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  (%rdi,%r8), %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi,%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .scalar_j_loop

.next_k:
    addq    $8, %r9               /* A_ik += 8 */
    addq    %rdx, %r11            /* B_k += stride_B */
    incq    %rcx
    jmp     .k_loop

.next_i:
    addq    %rbp, %rsi            /* A_i += stride_A */
    addq    %rdx, %rdi            /* tmp_i += stride_B */
    incq    %rax
    jmp     .i_loop

    /* ------------------------------------------------------------
     * Step 2: D = beta*D + tmp*C
     * For each i, for each l-vector, D[i,l_vec] = beta*D[i,l_vec] + sum_j tmp[i,j]*C[j,l_vec]
     * ------------------------------------------------------------ */
.second_matmul:
    /* stride_C = stride_D = nl*8 */
    movq    %r12, %rbp
    shlq    $3, %rbp              /* rbp = stride_C = stride_D */

    movq    %rbx, %rsi            /* rsi = D_i = D */
    movq    %r8, %rdi             /* rdi = tmp_i = tmp */
    xorq    %rax, %rax            /* i = 0 */
.i_loop2:
    cmpq    %r13, %rax
    jge     .done

    xorq    %rcx, %rcx            /* l_off = 0 (byte offset) */
.l_vec_loop:
    cmpq    %rbp, %rcx
    jge     .l_remainder

    vmovupd (%rsi,%rcx), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0   /* ymm0 = beta * D[i, l_vec] */

    movq    %r11, %r9             /* r9 = C_j = C */
    xorq    %r8, %r8              /* j byte offset = 0 */
.j_loop2:
    cmpq    %rdx, %r8             /* rdx = stride_B = nj*8 */
    jge     .j_loop2_end

    vmovsd  (%rdi,%r8), %xmm6
    vbroadcastsd %xmm6, %ymm6     /* ymm6 = tmp[i,j] */

    vmovupd (%r9,%rcx), %ymm7     /* load C[j, l_vec] */
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0

    addq    %rbp, %r9             /* C_j += stride_C */
    addq    $8, %r8
    jmp     .j_loop2

.j_loop2_end:
    vmovupd %ymm0, (%rsi,%rcx)    /* store D[i, l_vec] */
    addq    $32, %rcx
    jmp     .l_vec_loop

.l_remainder:
    /* Handle remaining l (nl % 4) */
    movq    %rbp, %rax
    subq    %rcx, %rax
    shrq    $3, %rax              /* remaining element count */
    testq   %rax, %rax
    jz      .next_i2
    movq    %rax, %r9             /* counter */
.scalar_l_loop:
    vmovsd  (%rsi,%rcx), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0   /* beta * D[i,l] */
    xorq    %r8, %r8
    movq    %r11, %r10            /* r10 = C_j = C */
.scalar_j_loop2:
    cmpq    %rdx, %r8
    jge     .scalar_j_loop2_end
    vmovsd  (%rdi,%r8), %xmm6     /* tmp[i,j] */
    vmulsd  (%r10,%rcx), %xmm6, %xmm6  /* tmp[i,j] * C[j,l] */
    vaddsd  %xmm6, %xmm0, %xmm0
    addq    %rbp, %r10            /* C_j += stride_C */
    addq    $8, %r8
    jmp     .scalar_j_loop2
.scalar_j_loop2_end:
    vmovsd  %xmm0, (%rsi,%rcx)
    addq    $8, %rcx
    decq    %r9
    jnz     .scalar_l_loop

.next_i2:
    addq    %rbp, %rsi            /* D_i += stride_D */
    addq    %rdx, %rdi            /* tmp_i += stride_B */
    incq    %rax
    jmp     .i_loop2

.done:
    vzeroupper
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
