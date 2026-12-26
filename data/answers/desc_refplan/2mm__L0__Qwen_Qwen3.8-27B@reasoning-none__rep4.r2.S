    .text
    .globl mm2
    .type mm2, @function

/*
void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A,
         const double *B, const double *C, double *D);

Arguments (System V):
  rdi = ni, rsi = nj, rdx = nk, rcx = nl
  r8  = tmp, r9  = A
  [rsp+8]  = B, [rsp+16] = C, [rsp+24] = D
  xmm0 = alpha, xmm1 = beta
*/

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    /* After 8 pushes:
       [rsp+0]=r11, [rsp+8]=r10, [rsp+16]=r15, [rsp+24]=r14,
       [rsp+32]=r13, [rsp+40]=r12, [rsp+48]=rbp, [rsp+56]=rbx,
       [rsp+64]=ret addr, [rsp+72]=B, [rsp+80]=C, [rsp+88]=D
    */

    movq    %rdi,  %r12         # r12 = ni
    movq    %rsi,  %r13         # r13 = nj
    movq    %rdx,  %r14         # r14 = nk
    movq    %rcx,  %r15         # r15 = nl
    movq    %r8,   %r10         # r10 = tmp
    movq    %r9,   %r11         # r11 = A
    movq    72(%rsp), %rbx      # rbx = B
    movq    80(%rsp), %rbp      # rbp = C
    movq    88(%rsp), %r8       # r8  = D

    /* Save alpha and beta to memory for later reload */
    movsd   %xmm0, 96(%rsp)     # [rsp+96] = alpha
    movsd   %xmm1, 104(%rsp)    # [rsp+104] = beta

    /*
     * Phase 1: tmp = alpha * (A * B)
     * tmp[i][j] = sum_{k=0}^{nk-1} alpha * A[i][k] * B[k][j]
     *
     * Strategy: for each i, zero the row of tmp, then for each k,
     *   s = alpha * A[i][k]
     *   for each group of 4 j's:
     *       tmp[i][j:j+4] += s * B[k][j:j+4]
     *
     * Registers:
     *   rax = i (outer), rcx = k, rdx = j offset
     *   rsi = tmp row pointer, rdi = A row pointer
     *   rbp = C (kept), rbx = B, r8 = D
     */

    /* Precompute vector lengths (nj and nl masked to multiples of 4) */
    andq    $-4, %rsi           # rsi = nj & -4 (will use as vector count for phase 1)
    movq    %r13, %rdi          # save nj in rdi temporarily
    andq    $-4, %rdi           # rdi = nj & -4 (for scalar tail comparison)

    /* i loop */
    xorq    %rax, %rax          # i = 0
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_done

    /* Set up pointers for row i */
    /* rsi = &tmp[i*nj], rdi = &A[i*nk] */
    movq    %rax, %rcx
    imulq   %r13, %rcx          # i * nj
    leaq    (%r10, %rcx, 8), %rsi   # rsi = &tmp[i][0]

    movq    %rax, %rdx
    imulq   %r14, %rdx          # i * nk
    leaq    (%r11, %rdx, 8), %rdi   # rdi = &A[i][0]

    /* Zero the tmp row (nj doubles) */
    movq    %r13, %rcx          # rcx = nj (count)
    leaq    (%rsi), %rdx        # rdx = write pointer
.Lzero_row:
    testq   %rcx, %rcx
    jle     .Lzero_row_done
    cmpq    $4, %rcx
    jb      .Lzero_row_scalar
    vpxor   %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lzero_row
.Lzero_row_scalar:
    testq   %rcx, %rcx
    jle     .Lzero_row_done
    vpxor   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lzero_row
.Lzero_row_done:

    /* k loop: k = 0 to nk-1 */
    xorq    %rcx, %rcx          # k = 0
.Lp1_k:
    cmpq    %r14, %rcx
    jge     .Lp1_next_i

    /* s = alpha * A[i][k] */
    leaq    (%rdi, %rcx, 8), %rdx    # rdx = &A[i][k]
    movsd   96(%rsp), %xmm1          # xmm1 = alpha
    mulsd   (%rdx), %xmm1            # xmm1 = alpha * A[i][k]
    vbroadcastsd %xmm1, %ymm2        # ymm2 = broadcast(s)

    /* j loop: process 4 at a time for vector part */
    xorq    %rdx, %rdx            # rdx = j offset (in elements)
    cmpq    %rsi, %rdx            # if nj & -4 == 0, skip vector part
    jge     .Lp1_j_tail

.Lp1_j_vec:
    cmpq    %rsi, %rdx            # rdx >= nj&-4?
    jge     .Lp1_j_tail

    /* B[k*nj + j : j+4] */
    movq    %rcx, %r10
    imulq   %r13, %r10            # k * nj
    addq    %rdx, %r10            # + j
    leaq    (%rbx, %r10, 8), %r10 # &B[k*nj + j]
    vmovupd (%r10), %ymm3         # ymm3 = B[k][j:j+4]

    /* tmp[i][j : j+4] += s * B[k][j:j+4] */
    vmulpd  %ymm2, %ymm3, %ymm3   # ymm3 = s * B[k][j:j+4]
    leaq    (%rsi, %rdx, 8), %r10 # &tmp[i][j]
    vmovupd (%r10), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)

    addq    $4, %rdx
    jmp     .Lp1_j_vec
.Lp1_j_tail:
    /* Scalar tail for remaining j's (nj % 4 elements) */
    cmpq    %r13, %rdx            # rdx >= nj?
    jge     .Lp1_k_end

.Lp1_j_scalar:
    cmpq    %r13, %rdx            # rdx >= nj?
    jge     .Lp1_k_end

    /* B[k*nj + j] */
    movq    %rcx, %r10
    imulq   %r13, %r10
    addq    %rdx, %r10
    leaq    (%rbx, %r10, 8), %r10
    movsd   (%r10), %xmm3         # xmm3 = B[k][j]

    /* tmp[i][j] += s * B[k][j] */
    mulsd   %xmm1, %xmm3          # xmm3 = s * B[k][j]
    leaq    (%rsi, %rdx, 8), %r10
    movsd   (%r10), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r10)

    incq    %rdx
    jmp     .Lp1_j_scalar
.Lp1_k_end:

    /* Advance A row pointer by 1 element for next k (A[i][k+1]) */
    addq    $8, %rdi
    incq    %rcx
    jmp     .Lp1_k
.Lp1_next_i:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    /*
     * Phase 2: D = beta * D + tmp * C
     * D[i][l] = beta * D[i][l] + sum_{k=0}^{nj-1} tmp[i][k] * C[k][l]
     *
     * Strategy: for each i:
     *   scale D[i][0:nl] by beta
     *   for each k (0 to nj-1):
     *       t = tmp[i][k]
     *       for each group of 4 l's:
     *           D[i][l:l+4] += t * C[k][l:l+4]
     */

    /* Precompute nl & -4 for vector loops */
    movq    %r15, %rsi
    andq    $-4, %rsi             # rsi = nl & -4

    /* i loop */
    xorq    %rax, %rax            # i = 0
.Lp2_i:
    cmpq    %r12, %rax
    jge     .Lp2_done

    /* Pointers: rsi was overwritten, so recompute */
    /* rdi = &D[i*nl], and we'll use rsi for tmp row */
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%r8, %rcx, 8), %rdi    # rdi = &D[i][0]

    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%r10, %rcx, 8), %rsi   # rsi = &tmp[i][0]

    /* Scale D[i][0:nl] by beta */
    movsd   104(%rsp), %xmm1        # xmm1 = beta
    vbroadcastsd %xmm1, %ymm2       # ymm2 = broadcast(beta)

    movq    %r15, %rcx              # rcx = nl (count)
    leaq    (%rdi), %rdx            # rdx = D row pointer
.Lscale_row:
    testq   %rcx, %rcx
    jle     .Lscale_row_done
    cmpq    $4, %rcx
    jb      .Lscale_row_scalar
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lscale_row
.Lscale_row_scalar:
    testq   %rcx, %rcx
    jle     .Lscale_row_done
    vmovupd (%rdx), %xmm3
    vmulpd  %ymm2, %xmm3, %xmm3
    vmovupd %xmm3, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscale_row
.Lscale_row_done:

    /* k loop: k = 0 to nj-1 (here k is the column index in tmp, row in C) */
    xorq    %rcx, %rcx            # k = 0
.Lp2_k:
    cmpq    %r13, %rcx            # k < nj?
    jge     .Lp2_next_i

    /* t = tmp[i][k] */
    leaq    (%rsi, %rcx, 8), %rdx
    movsd   (%rdx), %xmm1         # xmm1 = tmp[i][k]
    vbroadcastsd %xmm1, %ymm2     # ymm2 = broadcast(t)

    /* l loop: 4 at a time for vector part */
    xorq    %rdx, %rdx            # rdx = l offset
    movq    %r15, %rsi_tmp_save   # save nl in a scratch... 
                                  # Actually let's use r10 for nl&-4
    movq    %r15, %r10
    andq    $-4, %r10             # r10 = nl & -4

.Lp2_l_vec:
    cmpq    %r10, %rdx
    jge     .Lp2_l_tail

    /* C[k*nl + l : l+4] */
    movq    %rcx, %r11
    imulq   %r15, %r11            # k * nl
    addq    %rdx, %r11            # + l
    leaq    (%rbp, %r11, 8), %r11 # &C[k][l]
    vmovupd (%r11), %ymm3

    /* D[i][l:l+4] += t * C[k][l:l+4] */
    vmulpd  %ymm2, %ymm3, %ymm3
    leaq    (%rdi, %rdx, 8), %r11
    vmovupd (%r11), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11)

    addq    $4, %rdx
    jmp     .Lp2_l_vec
.Lp2_l_tail:
    /* Scalar tail */
    cmpq    %r15, %rdx
    jge     .Lp2_k_end

.Lp2_l_scalar:
    cmpq    %r15, %rdx
    jge     .Lp2_k_end

    /* C[k*nl + l] */
    movq    %rcx, %r11
    imulq   %r15, %r11
    addq    %rdx, %r11
    leaq    (%rbp, %r11, 8), %r11
    movsd   (%r11), %xmm3

    /* D[i][l] += t * C[k][l] */
    mulsd   %xmm1, %xmm3
    leaq    (%rdi, %rdx, 8), %r11
    movsd   (%r11), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r11)

    incq    %rdx
    jmp     .Lp2_l_scalar
.Lp2_k_end:

    incq    %rcx
    jmp     .Lp2_k
.Lp2_next_i:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
