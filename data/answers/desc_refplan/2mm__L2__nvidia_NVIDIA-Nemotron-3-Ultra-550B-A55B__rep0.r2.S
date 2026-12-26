/* mm2.S - AVX implementation of D = alpha*A*B*C + beta*D */

.text
.global mm2
.type mm2, @function

mm2:
    /* ----- prologue: save callee-saved registers ----- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ----- load stack arguments (B, C, D) ----- */
    /* after 6 pushes (48 bytes) + return address (8 bytes):
       Stack arguments at entry: D at 8(%rsp), C at 16(%rsp), B at 24(%rsp)
       After pushes: D at 56(%rsp), C at 64(%rsp), B at 72(%rsp) */
    movq    72(%rsp), %r10        /* B */
    movq    64(%rsp), %r11        /* C */
    movq    56(%rsp), %r12        /* D */

    /* ----- constants in registers ----- */
    /* rdi = ni, rsi = nj, rdx = nk, rcx = nl (preserved throughout) */
    /* r8 = tmp base, r9 = A base (will be reused) */
    /* xmm0 = alpha, xmm1 = beta */

    /* broadcast beta to ymm3 for scaling D rows */
    vbroadcastsd  %xmm1, %ymm3

    /* ============================================================
       Phase 1: tmp = alpha * A * B   (tmp is ni x nj)
       ------------------------------------------------------------
       rbx = i (row of tmp/A)
       r13 = pointer to current row of tmp (advances by nj*8)
       r14 = pointer to current row of A   (advances by nk*8)
       rbp = k
       r15 = pointer to current row of B   (advances by nj*8)
       rax = j (column index)
       r9  = nj & -4 (vector loop bound)
    ============================================================ */
    movq    %rsi, %r9
    andq    $-4, %r9                /* r9 = nj & -4 */

    xorq    %rbx, %rbx              /* i = 0 */
    movq    %r8, %r13               /* tmp row pointer = tmp */
    movq    %r9, %r14               /* A row pointer = A (r9 holds A base initially) */

.Lphase1_i_loop:
    cmpq    %rdi, %rbx
    jge     .Lphase1_done

    /* zero tmp row (vector + scalar) */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rax, %rax
.Lzero_vec:
    cmpq    %r9, %rax
    jge     .Lzero_scalar
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_scalar:
    cmpq    %rsi, %rax
    jge     .Lzero_done
    movq    %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar
.Lzero_done:

    /* set B row pointer to start of B */
    movq    %r10, %r15

    /* k loop */
    xorq    %rbp, %rbp
.Lphase1_k_loop:
    cmpq    %rdx, %rbp
    jge     .Lphase1_k_done

    /* s = alpha * A[i][k] */
    movsd   (%r14,%rbp,8), %xmm4
    mulsd   %xmm0, %xmm4            /* xmm4 = alpha * A[i][k] */
    vbroadcastsd %xmm4, %ymm2       /* broadcast s to ymm2 */

    /* j vector loop */
    xorq    %rax, %rax
.Lphase1_j_vec:
    cmpq    %r9, %rax
    jge     .Lphase1_j_scalar
    vmovupd (%r15,%rax,8), %ymm4    /* load B[k][j:j+4] */
    vmulpd  %ymm2, %ymm4, %ymm4     /* ymm4 = s * B[k][j:j+4] */
    vmovupd (%r13,%rax,8), %ymm5    /* load tmp[i][j:j+4] */
    vaddpd  %ymm4, %ymm5, %ymm5     /* accumulate */
    vmovupd %ymm5, (%r13,%rax,8)    /* store back */
    addq    $4, %rax
    jmp     .Lphase1_j_vec

.Lphase1_j_scalar:
    cmpq    %rsi, %rax
    jge     .Lphase1_j_done
    movsd   (%r15,%rax,8), %xmm5
    mulsd   %xmm4, %xmm5            /* xmm5 = s * B[k][j] */
    addsd   (%r13,%rax,8), %xmm5
    movsd   %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lphase1_j_scalar

.Lphase1_j_done:
    /* advance B row pointer by nj*8 */
    leaq    (%r15,%rsi,8), %r15
    incq    %rbp
    jmp     .Lphase1_k_loop

.Lphase1_k_done:
    /* advance tmp row pointer by nj*8 */
    leaq    (%r13,%rsi,8), %r13
    /* advance A row pointer by nk*8 */
    leaq    (%r14,%rdx,8), %r14
    incq    %rbx
    jmp     .Lphase1_i_loop

.Lphase1_done:

    /* ============================================================
       Phase 2: D = beta*D + tmp*C   (D is ni x nl)
       ------------------------------------------------------------
       rbx = i
       r13 = pointer to current row of tmp (advances by nj*8)
       r14 = pointer to current row of D   (advances by nl*8)
       rbp = j
       r15 = pointer to current row of C   (advances by nl*8)
       rax = l (column index)
       r9  = nl & -4
    ============================================================ */
    movq    %rcx, %r9
    andq    $-4, %r9                /* r9 = nl & -4 */

    /* reset pointers */
    movq    %r8, %r13               /* tmp row pointer = tmp */
    movq    %r12, %r14              /* D row pointer = D */

    xorq    %rbx, %rbx              /* i = 0 */

.Lphase2_i_loop:
    cmpq    %rdi, %rbx
    jge     .Lphase2_done

    /* scale D row by beta (vector + scalar) */
    xorq    %rax, %rax
.Lscale_vec:
    cmpq    %r9, %rax
    jge     .Lscale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
.Lscale_scalar:
    cmpq    %rcx, %rax
    jge     .Lscale_done
    movsd   (%r14,%rax,8), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lscale_scalar
.Lscale_done:

    /* set C row pointer to start of C */
    movq    %r11, %r15

    /* j loop over tmp row */
    xorq    %rbp, %rbp
.Lphase2_j_loop:
    cmpq    %rsi, %rbp
    jge     .Lphase2_j_done

    /* t = tmp[i][j] */
    movsd   (%r13,%rbp,8), %xmm4
    vbroadcastsd %xmm4, %ymm2       /* broadcast t to ymm2 */

    /* l vector loop */
    xorq    %rax, %rax
.Lphase2_l_vec:
    cmpq    %r9, %rax
    jge     .Lphase2_l_scalar
    vmovupd (%r15,%rax,8), %ymm4    /* load C[j][l:l+4] */
    vmulpd  %ymm2, %ymm4, %ymm4     /* ymm4 = t * C[j][l:l+4] */
    vmovupd (%r14,%rax,8), %ymm5    /* load D[i][l:l+4] */
    vaddpd  %ymm4, %ymm5, %ymm5     /* accumulate */
    vmovupd %ymm5, (%r14,%rax,8)    /* store back */
    addq    $4, %rax
    jmp     .Lphase2_l_vec

.Lphase2_l_scalar:
    cmpq    %rcx, %rax
    jge     .Lphase2_l_done
    movsd   (%r15,%rax,8), %xmm5
    mulsd   %xmm2, %xmm5            /* xmm2 holds t (low 64 bits of ymm2) */
    addsd   (%r14,%rax,8), %xmm5
    movsd   %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lphase2_l_scalar

.Lphase2_l_done:
    /* advance C row pointer by nl*8 */
    leaq    (%r15,%rcx,8), %r15
    incq    %rbp
    jmp     .Lphase2_j_loop

.Lphase2_j_done:
    /* advance tmp row pointer by nj*8 */
    leaq    (%r13,%rsi,8), %r13
    /* advance D row pointer by nl*8 */
    leaq    (%r14,%rcx,8), %r14
    incq    %rbx
    jmp     .Lphase2_i_loop

.Lphase2_done:

    /* ----- epilogue ----- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
