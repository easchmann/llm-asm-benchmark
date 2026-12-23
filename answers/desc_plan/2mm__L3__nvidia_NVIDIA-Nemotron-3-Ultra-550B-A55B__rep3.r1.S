.section .text
.align 16
.globl mm2
.type mm2,@function

mm2:
    /* ============================================================
     * Prologue: save callee-saved registers and load stack args
     * ============================================================ */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack layout after 6 pushes (48 bytes):
     *   [rsp+56] = B, [rsp+64] = C, [rsp+72] = D
     */
    movq    56(%rsp), %r10        /* B */
    movq    64(%rsp), %r11        /* C */
    movq    72(%rsp), %rbp        /* D (keep in rbp for phase 2) */

    /* Register arguments:
     *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
     *   r8  = tmp, r9 = A
     *   xmm0 = alpha, xmm1 = beta
     */
    movq    %rdi, %r14            /* ni */
    movq    %rsi, %r15            /* nj */
    movq    %rdx, %r13            /* nk */
    movq    %rcx, %r12            /* nl */
    /* r8 = tmp, r9 = A */

    /* Broadcast alpha and beta to YMM0 and YMM1 */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = alpha */
    vbroadcastsd  %xmm1, %ymm1    /* ymm1 = beta  */

    /* Compute stride_A = nk * 8 */
    leaq    (,%r13,8), %rbx       /* rbx = stride_A */

    /* Compute stride_tmp = nj * 8 */
    leaq    (,%r15,8), %rax       /* rax = stride_tmp */

    /* ============================================================
     * PHASE 1: tmp = alpha * (A * B)
     * tmp: ni x nj, A: ni x nk, B: nk x nj
     * ============================================================ */

    /* ---- Zero tmp ---- */
    testq   %r14, %r14
    je      .phase2a
    movq    %r8, %rdi             /* rdi = tmp base */
    xorq    %rsi, %rsi            /* row index i = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2   /* ymm2 = 0 */

.zero_rows:
    movq    %rdi, %rdx            /* rdx = current row of tmp */
    movq    %r15, %rcx            /* rcx = nj */
    shrq    $2, %rcx              /* rcx = nj/4 */
    jz      .zero_row_scalar

.zero_row_vec:
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .zero_row_vec

.zero_row_scalar:
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      .zero_row_done
    vxorpd  %xmm3, %xmm3, %xmm3
.zero_row_scalar_loop:
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .zero_row_scalar_loop

.zero_row_done:
    addq    %rax, %rdi            /* next row of tmp (stride_tmp in rax) */
    incq    %rsi
    cmpq    %r14, %rsi
    jne     .zero_rows

    /* ---- Compute tmp = alpha * A * B ---- */
    /* r9 = A base, r10 = B base, r8 = tmp base */
    movq    %r9, %rdi             /* rdi = current row of A (A_row) */
    movq    %r8, %rsi             /* rsi = current row of tmp (tmp_row) */
    movq    %r14, %rcx            /* rcx = ni counter */

.outer_i:
    movq    %rdi, %r9             /* r9 = A_ptr (walks along A row) */
    movq    %r10, %r11            /* r11 = B_row (starts at B base) */
    movq    %r13, %r8             /* r8 = nk counter */

.inner_k:
    /* Load A[i,k] and compute alpha * A[i,k] */
    vmovsd  (%r9), %xmm2          /* xmm2 = A[i,k] */
    vmulsd  %xmm0, %xmm2, %xmm2   /* xmm2 = alpha * A[i,k] */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = broadcast(alpha * A[i,k]) */

    movq    %rsi, %rdi            /* rdi = tmp_ptr (walks along tmp row) */
    movq    %r11, %rdx            /* rdx  = B_ptr (walks along B row) */

    /* Vector loop over j (step 4) */
    movq    %r15, %rax            /* rax = nj */
    shrq    $2, %rax              /* rax = nj/4 */
    jz      .inner_k_scalar

.inner_k_vec:
    vmovupd (%rdx), %ymm3         /* load 4 B[k,j] */
    vmovupd (%rdi), %ymm4         /* load 4 tmp[i,j] */
    vfmadd231pd %ymm2, %ymm3, %ymm4  /* ymm4 = ymm4 + ymm2 * ymm3 */
    vmovupd %ymm4, (%rdi)         /* store back to tmp */
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %rax
    jnz     .inner_k_vec

.inner_k_scalar:
    movq    %r15, %rax
    andq    $3, %rax              /* remainder nj%4 */
    jz      .inner_k_advance
.inner_k_scalar_loop:
    vmovsd  (%rdx), %xmm3
    vmovsd  (%rdi), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%rdi)
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %rax
    jnz     .inner_k_scalar_loop

.inner_k_advance:
    addq    $8, %r9               /* advance A_ptr by 8 */
    addq    %rax, %r11            /* advance B_row by stride_tmp (rax still holds stride_tmp? No, rax was nj/4 then nj%3. We need stride_tmp in a register.) */
    /* We have stride_tmp in %rax? Actually we stored stride_tmp in %rax earlier, but we overwrote it.
       Let's keep stride_tmp in a dedicated register. We have %rbx = stride_A, we can use %rbp? But rbp = D base.
       We have %r12 = nl, %r13 = nk, %r14 = ni, %r15 = nj.
       We can store stride_tmp in %r12? But we need nl later. We can recompute stride_tmp each time or keep it in a register.
       Since we have %rax free after the vector/scalar loops, we can recompute stride_tmp here:
       leaq (,%r15,8), %rax   (but r15 = nj). That's fine. */
    leaq    (,%r15,8), %rax       /* rax = stride_tmp */
    addq    %rax, %r11            /* advance B_row by stride_tmp */
    decq    %r8
    jnz     .inner_k

    /* Advance to next row of A and tmp */
    addq    %rbx, %rdi            /* A_row += stride_A */
    addq    %rax, %rsi            /* tmp_row += stride_tmp (rax = stride_tmp) */
    decq    %rcx
    jnz     .outer_i

    /* ============================================================
     * PHASE 2a: D = beta * D
     * D is ni x nl
     * ============================================================ */

.phase2a:
    movq    %rbp, %rdi            /* rdi = D base */
    movq    %r14, %rsi            /* rsi = ni counter */

.scale_D_rows:
    movq    %rdi, %rdx            /* rdx = current D row */
    movq    %r12, %rcx            /* rcx = nl */
    shrq    $2, %rcx              /* rcx = nl/4 */
    jz      .scale_D_scalar

.scale_D_vec:
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2   /* ymm2 = beta * ymm2 */
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .scale_D_vec

.scale_D_scalar:
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .scale_D_row_done
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .scale_D_scalar

.scale_D_row_done:
    /* stride_D = nl * 8 */
    leaq    (,%r12,8), %rax
    addq    %rax, %rdi
    decq    %rsi
    jnz     .scale_D_rows

    /* ============================================================
     * PHASE 2b: D += tmp * C
     * tmp: ni x nj, C: nj x nl, D: ni x nl
     * ============================================================ */
    movq    64(%rsp), %r11        /* reload C base */
    movq    %rbp, %rdi            /* rdi = current row of D */
    movq    %r8, %rsi             /* rsi = current row of tmp */

.phase2b_outer_i:
    movq    %r11, %rdx            /* rdx = current row of C (starts at C base) */
    movq    %r15, %rcx            /* rcx = nj */

.phase2b_middle_j:
    /* Load tmp[i,j] and broadcast */
    vmovsd  (%rsi), %xmm2
    vbroadcastsd %xmm2, %ymm2

    movq    %rdi, %r8             /* r8 = pointer into D row */
    movq    %rdx, %r9             /* r9 = pointer into C row */

    /* Vector loop over l (step 4) */
    movq    %r12, %rax            /* rax = nl */
    shrq    $2, %rax              /* rax = nl/4 */
    jz      .phase2b_scalar_l

.phase2b_vec_l:
    vmovupd (%r9), %ymm3          /* load 4 C[j,l] */
    vmovupd (%r8), %ymm4          /* load 4 D[i,l] */
    vfmadd231pd %ymm2, %ymm3, %ymm4  /* ymm4 = ymm4 + ymm2 * ymm3 */
    vmovupd %ymm4, (%r8)          /* store back to D */
    addq    $32, %r9
    addq    $32, %r8
    decq    %rax
    jnz     .phase2b_vec_l

.phase2b_scalar_l:
    movq    %r12, %rax
    andq    $3, %rax
    jz      .phase2b_advance_C
.phase2b_scalar_l_loop:
    vmovsd  (%r9), %xmm3
    vmovsd  (%r8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%r8)
    addq    $8, %r9
    addq    $8, %r8
    decq    %rax
    jnz     .phase2b_scalar_l_loop

.phase2b_advance_C:
    /* Advance C row by stride_C = nl * 8 */
    leaq    (,%r12,8), %rax
    addq    %rax, %rdx
    addq    $8, %rsi              /* advance tmp column */
    decq    %rcx
    jnz     .phase2b_middle_j

    /* Advance D row and tmp row */
    leaq    (,%r12,8), %rax
    addq    %rax, %rdi
    leaq    (,%r15,8), %rax
    addq    %rax, %rsi
    decq    %r14                  /* ni counter */
    jnz     .phase2b_outer_i

    /* ============================================================
     * Epilogue
     * ============================================================ */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
