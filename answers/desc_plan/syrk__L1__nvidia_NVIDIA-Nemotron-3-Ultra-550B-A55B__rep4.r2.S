.text
.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---- Argument copy & precomputation ---- */
    movq    %rdi, %rbx            /* rbx = n */
    movq    %rsi, %rbp            /* rbp = m */
    movq    %rdx, %r12            /* r12 = C base */
    movq    %rcx, %r13            /* r13 = A base */

    leaq    (,%rbp,8), %r14       /* r14 = m * 8 = m8 (A row stride in bytes) */
    leaq    (,%rbx,8), %r15       /* r15 = n * 8 = n8 (C row stride in bytes) */

    /* m_vec_elements = m & ~3 */
    movq    %rbp, %rax
    andq    $-4, %rax
    /* m_vec_bytes = m_vec_elements * 8 */
    movq    %rax, %r10
    shlq    $3, %r10

    /* ---- Outer loop over i (0 .. n-1) ---- */
    xorq    %rax, %rax            /* i = 0 */
    movq    %r13, %rdx            /* rowA_i = A base */
    movq    %r12, %rsi            /* rowC_i = C base */

.outer_loop:
    cmpq    %rbx, %rax
    jge     .outer_done

    /* ---- Inner loop over j (0 .. i) ---- */
    xorq    %rcx, %rcx            /* j = 0 */
    movq    %r13, %rdi            /* rowA_j = A base */
    movq    %rsi, %r8             /* C_ptr  = &C[i][0] */

.inner_loop:
    cmpq    %rax, %rcx
    jg      .inner_done

    /* ---- Dot product of rowA_i (rdx) and rowA_j (rdi) ---- */
    vxorpd  %ymm2, %ymm2, %ymm2   /* vector accumulator = 0 */
    xorq    %r9, %r9              /* k_bytes = 0 */

.vec_loop:
    cmpq    %r10, %r9
    jge     .vec_done

    vmovupd (%rdx,%r9), %ymm3     /* load 4 doubles from A[i][k] */
    vmovupd (%rdi,%r9), %ymm4     /* load 4 doubles from A[j][k] */
    vmulpd  %ymm4, %ymm3, %ymm3   /* multiply */
    vaddpd  %ymm3, %ymm2, %ymm2   /* accumulate */
    addq    $32, %r9              /* advance by 4*8 bytes */
    jmp     .vec_loop

.vec_done:
    /* Horizontal reduction of ymm2 -> xmm2 (sum in low 64 bits) */
    vextractf128 $1, %ymm2, %xmm3 /* high 128 bits */
    vaddpd       %xmm3, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2

    /* Remainder loop (scalar) for m % 4 != 0 */
    movq    %r10, %r9             /* r9 = m_vec_bytes */

.rem_loop:
    cmpq    %r14, %r9             /* compare with m8 (end of row) */
    jge     .rem_done
    vmovsd  (%rdx,%r9), %xmm5     /* load A[i][k] */
    vmovsd  (%rdi,%r9), %xmm6     /* load A[j][k] */
    vmulsd  %xmm6, %xmm5, %xmm5   /* multiply */
    vaddsd  %xmm5, %xmm2, %xmm2   /* accumulate directly into xmm2 */
    addq    $8, %r9
    jmp     .rem_loop

.rem_done:
    /* ---- Update C[i][j] ---- */
    vmulsd  %xmm0, %xmm2, %xmm2   /* sum * alpha */
    vmovsd  (%r8), %xmm3          /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3   /* C[i][j] * beta */
    vaddsd  %xmm3, %xmm2, %xmm2   /* beta*C + alpha*sum */
    vmovsd  %xmm2, (%r8)          /* store back */

    /* Advance inner loop */
    addq    %r14, %rdi            /* rowA_j += m8 */
    addq    $8, %r8               /* C_ptr  += 8 */
    incq    %rcx
    jmp     .inner_loop

.inner_done:
    /* Advance outer loop */
    addq    %r14, %rdx            /* rowA_i += m8 */
    addq    %r15, %rsi            /* rowC_i += n8 */
    incq    %rax
    jmp     .outer_loop

.outer_done:
    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
