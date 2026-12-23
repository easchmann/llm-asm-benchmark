.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load B, C, D from stack (7th, 8th, 9th arguments) */
    movq    56(%rsp), %r10      /* B */
    movq    64(%rsp), %r11      /* C */
    movq    72(%rsp), %r12      /* D */

    /* Broadcast beta to ymm3 for phase 2 scaling */
    vbroadcastsd %xmm1, %ymm3   /* ymm3 = beta */

    /*------------------------------------------------------------------
     * Phase 1: tmp = alpha * A * B
     *-----------------------------------------------------------------*/
    /* rdi = ni, rsi = nj, rdx = nk, rcx = nl (unused in phase1)
       r8  = tmp,  r9  = A (will become nj & -4), r10 = B, r11 = C, r12 = D
       r13 = tmp_row, r14 = A_row, r15 = B_row
       rbx = i, rbp = k, rax = j (and temporary) */

    /* Save A base to r14 before overwriting r9 */
    movq    %r9, %r14           /* r14 = A_row = A */

    /* Compute nj & -4 for vector loop limit */
    movq    %rsi, %r9
    andq    $-4, %r9            /* r9 = nj & -4 */

    /* Initialize tmp_row = tmp */
    movq    %r8, %r13           /* r13 = tmp_row */

    /* Outer loop over i */
    xorq    %rbx, %rbx          /* i = 0 */
    testq   %rdi, %rdi
    je      .phase2

.loop_i_phase1:
    /* Zero tmp_row[0:nj] */
    xorq    %rax, %rax          /* j = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4 /* zero vector */

.zero_vec_phase1:
    cmpq    %r9, %rax
    jge     .zero_scalar_phase1
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .zero_vec_phase1

.zero_scalar_phase1:
    cmpq    %rsi, %rax
    jge     .zero_done_phase1
    movq    $0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .zero_scalar_phase1

.zero_done_phase1:

    /* Inner loop over k */
    xorq    %rbp, %rbp          /* k = 0 */
    testq   %rdx, %rdx
    je      .next_i_phase1

.loop_k_phase1:
    /* Compute B_row = B + k * (nj*8) */
    movq    %rsi, %rax
    salq    $3, %rax            /* rax = nj*8 */
    imulq   %rbp, %rax          /* rax = k * nj*8 */
    addq    %r10, %rax          /* rax = B_row */
    movq    %rax, %r15          /* r15 = B_row */

    /* Load a = alpha * A[i][k] and broadcast */
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2 /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2   /* ymm2 = broadcast(a) */

    /* Vectorized inner loop over j (step 4) */
    xorq    %rax, %rax          /* j = 0 */

.loop_j_vec_phase1:
    cmpq    %r9, %rax
    jge     .loop_j_scalar_phase1
    vmovupd (%r13,%rax,8), %ymm4        /* load tmp[j:j+4] */
    vmovupd (%r15,%rax,8), %ymm5        /* load B_row[j:j+4] */
    vmulpd  %ymm2, %ymm5, %ymm5         /* ymm5 *= a */
    vaddpd  %ymm5, %ymm4, %ymm4         /* ymm4 += ymm5 */
    vmovupd %ymm4, (%r13,%rax,8)        /* store tmp[j:j+4] */
    addq    $4, %rax
    jmp     .loop_j_vec_phase1

/* Scalar tail for j */
.loop_j_scalar_phase1:
    cmpq    %rsi, %rax
    jge     .next_k_phase1
    vmovsd  (%r15,%rax,8), %xmm4        /* load B_row[j] */
    vmulsd  %xmm2, %xmm4, %xmm4         /* xmm4 *= a */
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4 /* xmm4 += tmp[j] */
    vmovsd  %xmm4, (%r13,%rax,8)        /* store tmp[j] */
    addq    $1, %rax
    jmp     .loop_j_scalar_phase1

.next_k_phase1:
    addq    $1, %rbp
    cmpq    %rdx, %rbp
    jl      .loop_k_phase1

.next_i_phase1:
    /* Advance row pointers: tmp_row += nj*8, A_row += nk*8 */
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rdx,8), %r14
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .loop_i_phase1

    /*------------------------------------------------------------------
     * Phase 2: D = beta * D + tmp * C
     *-----------------------------------------------------------------*/
    /* rdi = ni, rsi = nj, rdx = nk (unused), rcx = nl
       r8  = tmp, r9 = nl & -4, r10 = B (unused), r11 = C, r12 = D
       r13 = tmp_row, r14 = D_row, r15 = C_row
       rbx = i, rbp = j, rax = l (and temporary) */

.phase2:
    /* Compute nl & -4 for vector loop limit */
    movq    %rcx, %r9
    andq    $-4, %r9            /* r9 = nl & -4 */

    /* Initialize tmp_row = tmp, D_row = D */
    movq    %r8, %r13           /* tmp_row */
    movq    %r12, %r14          /* D_row */

    /* Outer loop over i */
    xorq    %rbx, %rbx          /* i = 0 */
    testq   %rdi, %rdi
    je      .end

.loop_i_phase2:
    /* Scale D_row by beta */
    xorq    %rax, %rax          /* l = 0 */

.scale_vec_phase2:
    cmpq    %r9, %rax
    jge     .scale_scalar_phase2
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .scale_vec_phase2

.scale_scalar_phase2:
    cmpq    %rcx, %rax
    jge     .scale_done_phase2
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    addq    $1, %rax
    jmp     .scale_scalar_phase2

.scale_done_phase2:

    /* Inner loop over j */
    xorq    %rbp, %rbp          /* j = 0 */
    testq   %rsi, %rsi
    je      .next_i_phase2

.loop_j_phase2:
    /* Compute C_row = C + j * (nl*8) */
    movq    %rcx, %rax
    salq    $3, %rax            /* rax = nl*8 */
    imulq   %rbp, %rax          /* rax = j * nl*8 */
    addq    %r11, %rax          /* rax = C_row */
    movq    %rax, %r15          /* r15 = C_row */

    /* Load t = tmp[i][j] and broadcast */
    vmovsd  (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   /* ymm2 = broadcast(t) */

    /* Vectorized inner loop over l (step 4) */
    xorq    %rax, %rax          /* l = 0 */

.loop_l_vec_phase2:
    cmpq    %r9, %rax
    jge     .loop_l_scalar_phase2
    vmovupd (%r14,%rax,8), %ymm4        /* load D[l:l+4] */
    vmovupd (%r15,%rax,8), %ymm5        /* load C_row[l:l+4] */
    vmulpd  %ymm2, %ymm5, %ymm5         /* ymm5 *= t */
    vaddpd  %ymm5, %ymm4, %ymm4         /* ymm4 += ymm5 */
    vmovupd %ymm4, (%r14,%rax,8)        /* store D[l:l+4] */
    addq    $4, %rax
    jmp     .loop_l_vec_phase2

/* Scalar tail for l */
.loop_l_scalar_phase2:
    cmpq    %rcx, %rax
    jge     .next_j_phase2
    vmovsd  (%r15,%rax,8), %xmm4        /* load C_row[l] */
    vmulsd  %xmm2, %xmm4, %xmm4         /* xmm4 *= t */
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4 /* xmm4 += D[l] */
    vmovsd  %xmm4, (%r14,%rax,8)        /* store D[l] */
    addq    $1, %rax
    jmp     .loop_l_scalar_phase2

.next_j_phase2:
    addq    $1, %rbp
    cmpq    %rsi, %rbp
    jl      .loop_j_phase2

.next_i_phase2:
    /* Advance row pointers: tmp_row += nj*8, D_row += nl*8 */
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rcx,8), %r14
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .loop_i_phase2

.end:
    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
