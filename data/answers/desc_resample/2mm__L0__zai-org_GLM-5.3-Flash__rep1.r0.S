# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# tmp = alpha * A * B        (ni x nk  *  nk x nj  -> ni x nj)
# D   = beta * D + tmp * C   (ni x nj  *  nj x nl  -> ni x nl)
#
# Row-major layout: element (i,j) of a matrix with c columns is at i*c+j.

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp               # scratch slots below saved regs

    # ---- register map ------------------------------------------------
    # r13 = ni (row counter, counts down)
    # r14 = nj (phase 1) / nl (phase 2)
    # r15 = nk (phase 1) / nj (phase 2, k counter source)
    # r11 = leading pointer into A (runs continuously over rows)
    # r12 = leading pointer into tmp rows
    # r9  = B base
    # %rdx = leading pointer into B rows (phase 1) / C rows (phase 2)
    # %r10 = leading pointer into D rows (phase 2)
    # xmm0..xmm3: scratch / broadcast values
    # xmm15: beta broadcast pair (phase 2)
    # [rbp-48] = alpha   [rbp-56] = beta   [rbp-64] = nl
    #
    # stack args: 16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
    # ------------------------------------------------------------------

    movsd   %xmm0, -48(%rbp)        # alpha
    movsd   %xmm1, -56(%rbp)        # beta
    movq    %rcx, -64(%rbp)         # nl

    movq    %rdi, %r13              # ni
    movq    %rsi, %r14              # nj
    movq    %rdx, %r15              # nk

    movapd  %xmm1, %xmm15
    unpcklpd %xmm15, %xmm15         # beta in both lanes for phase 2

    movq    %r9,  %r11              # A base / running A row pointer
    movq    16(%rbp), %r9           # B base
    movq    %r8,  %r12              # tmp running row pointer

# ================= Phase 1: tmp = alpha * A * B ======================
# for each row i:
#   zero tmp row
#   for k in 0..nk-1:
#     a   = alpha * A[i][k]        (A advances 1 element per k)
#     tmp[i][*] += a * B[k][*]     (B row base advances nj per k)
.Lp1_row:
    # --- zero the current tmp row (nj doubles) ---
    movq    %r12, %rax
    movq    %r14, %rsi              # j counter
.Lp1_zero:
    cmpq    $2, %rsi
    jb      .Lp1_zero_tail
    pxor    %xmm0, %xmm0
    movupd  %xmm0, (%rax)
    addq    $16, %rax
    subq    $2, %rsi
    jmp     .Lp1_zero
.Lp1_zero_tail:
    testq   %rsi, %rsi
    jz      .Lp1_zero_done
    pxor    %xmm0, %xmm0
    movsd   %xmm0, (%rax)
.Lp1_zero_done:

    # --- accumulate over k ---
    movq    %r9,  %rdx              # B row pointer for k = 0
    movq    %r15, %rcx              # k counter = nk
.Lp1_k:
    movsd   (%r11), %xmm0           # A[i][k]
    mulsd   -48(%rbp), %xmm0        # alpha * A[i][k]
    movapd  %xmm0, %xmm3
    unpcklpd %xmm3, %xmm3           # broadcast a into both lanes

    movq    %r12, %rax              # current tmp row start
    movq    %r14, %rsi              # j counter = nj
.Lp1_j:
    cmpq    $2, %rsi
    jb      .Lp1_j_tail
    movupd  (%rax), %xmm1           # tmp[i][j..j+1]
    movupd  (%rdx), %xmm2           # B[k][j..j+1]
    mulpd   %xmm3, %xmm2            # a * B[k][j..j+1]
    addpd   %xmm2, %xmm1
    movupd  %xmm1, (%rax)
    addq    $16, %rax
    addq    $16, %rdx
    subq    $2, %rsi
    jmp     .Lp1_j
.Lp1_j_tail:
    testq   %rsi, %rsi
    jz      .Lp1_j_done
    movsd   (%rax), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rax)
.Lp1_j_done:
    # rdx has advanced by exactly nj*8 -> next B row for next k
    addq    $8, %r11                # next A[i][k+1]
    decq    %rcx
    jnz     .Lp1_k

    leaq    (%r12,%r14,8), %r12     # tmp row += nj
    decq    %r13
    jnz     .Lp1_row

# ================= Phase 2: D = beta*D + tmp*C =======================
    movq    %r14, %r15              # r15 = nj (k loop bound)
    movq    -64(%rbp), %r14         # r14 = nl
    movq    %r8,  %r12              # tmp running row pointer
    movq    32(%rbp), %r10          # D running row pointer
    movq    24(%rbp), %rdx          # C running row pointer (reset per i)
    # r13 still = ni (counts down)
.Lp2_row:
    # --- D[i][*] *= beta ---
    movq    %r10, %rax
    movq    %r14, %rsi              # j counter = nl
.Lp2_scale:
    cmpq    $2, %rsi
    jb      .Lp2_scale_tail
    movupd  (%rax), %xmm1
    mulpd   %xmm15, %xmm1
    movupd  %xmm1, (%rax)
    addq    $16, %rax
    subq    $2, %rsi
    jmp     .Lp2_scale
.Lp2_scale_tail:
    testq   %rsi, %rsi
    jz      .Lp2_scale_done
    movsd   -56(%rbp), %xmm1        # beta
    movsd   (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rax)
.Lp2_scale_done:

    # --- D[i][j] += tmp[i][k] * C[k][j] for all k ---
    movq    %r15, %rcx              # k counter = nj (counts down)
.Lp2_k:
    movsd   -8(%r12,%rcx,8), %xmm0  # tmp[i][rcx-1]
    movapd  %xmm0, %xmm3
    unpcklpd %xmm3, %xmm3           # broadcast t

    movq    %r10, %rax              # current D row start
    movq    %r14, %rsi              # j counter = nl
.Lp2_j:
    cmpq    $2, %rsi
    jb      .Lp2_j_tail
    movupd  (%rax), %xmm1           # D[i][j..j+1]
    movupd  (%rdx), %xmm2           # C[k][j..j+1]
    mulpd   %xmm3, %xmm2            # t * C[k][j..j+1]
    addpd   %xmm2, %xmm1
    movupd  %xmm1, (%rax)
    addq    $16, %rax
    addq    $16, %rdx
    subq    $2, %rsi
    jmp     .Lp2_j
.Lp2_j_tail:
    testq   %rsi, %rsi
    jz      .Lp2_j_done
    movsd   (%rax), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rax)
.Lp2_j_done:
    # rdx has advanced by exactly nl*8 -> next C row for next k
    decq    %rcx
    jnz     .Lp2_k

    leaq    (%r10,%r14,8), %r10     # D row += nl
    leaq    (%r12,%r15,8), %r12     # tmp row += nj
    decq    %r13
    jnz     .Lp2_row

    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
