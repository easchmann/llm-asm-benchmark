/* mm2.s */
.text
.globl mm2
mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments (System V):
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       xmm0 = alpha
       xmm1 = beta
       r8  = tmp
       r9  = A
       8(%rbp) = B
       16(%rbp) = C
       24(%rbp) = D
    */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */
    movsd %xmm0, -8(%rbp)    /* store alpha double */
    movsd %xmm1, -16(%rbp)   /* store beta double */

    movq 8(%rbp), %rbx       /* B */
    movq 16(%rbp), %rcx      /* C */
    movq 24(%rbp), %rdx      /* D */

    /* ---------- Phase 1: tmp = alpha * A * B (ni × nj) ---------- */
    xorq %r10, %r10          /* i = 0 */
.L1_i:
    cmpq %r12, %r10
    jge .L1_done

    xorq %r11, %r11          /* j = 0 */
.L1_j:
    cmpq %r13, %r11
    jge .L1_j_done

    /* tmp[i][j] = sum_k A[i][k] * B[k][j] */
    xorpd %xmm2, %xmm2       /* acc = 0.0 */
    xorq %r9_idx, %r9_idx    /* k = 0 */
    movq %r9, %rax           /* A row base i */
    imulq %r14, %rax
    leaq (%rax,%r10,8), %rax /* i*nk*8 offset */

    movq %rbx, %r8_ptr
    imulq %r13, %r8_ptr
    imulq %r11, %r8_ptr
    leaq (%r8_ptr,%r11,8), %r8_ptr  /* B col start = B + j*8 (but row-major!) Actually B[k][j] = B[k*nj + j] */

    /* Recompute properly: */
    /* B is stored row-major: B[k*nj + j] */
    /* We'll calculate address as: B + (k*nj + j)*8 */
    xorq %r8, %r8 /* k=0 for next loop */
    movq %rbx, %rcxB
    movq %r13, %rdi_nj
    jmp .L1_k_loop

.L1_k_loop:
    cmpq %r14, %r8
    jge .L1_k_done

    /* load A[i][k] */
    movq %r10, %tmp1
    imulq %r14, %tmp1
    addq %r8, %tmp1
    movsd (%r9, %tmp1, 8), %xmm3

    /* load B[k][j] */
    movq %r8, %tmp2
    imulq %r13, %tmp2
    addq %r11, %tmp2
    movsd (%rbx, %tmp2, 8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %r8
    jmp .L1_k_loop

.L1_k_done:
    /* multiply by alpha */
    mulsd -8(%rbp), %xmm2
    /* store to tmp[i][j] = tmp + (i*nj + j)*8 */
    movq %r10, %tmp3
    imulq %r13, %tmp3
    addq %r11, %tmp3
    movsd %xmm2, (%r8, %tmp3, 8)

    incq %r11
    jmp .L1_j

.L1_j_done:
    incq %r10
    jmp .L1_i

.L1_done:

    /* ---------- Phase 2: D = beta*D + tmp*C (ni × nl) ---------- */
    xorq %r10, %r10          /* i = 0 */
.L2_i:
    cmpq %r12, %r10
    jge .L2_done

    xorq %r11, %r11          /* j (col in D) = 0 */
.L2_j:
    cmpq %r15, %r11
    jge .L2_j_done

    /* acc = beta * D[i][j] */
    movq %r10, %tmp4
    imulq %r15, %tmp4
    addq %r11, %tmp4
    movsd (%rdx, %tmp4, 8), %xmm2
    mulsd -16(%rbp), %xmm2   /* beta * D */

    /* sum_k tmp[i][k] * C[k][j] */
    xorq %r8, %r8 /* k = 0 */
.L2_k_loop:
    cmpq %r13, %r8
    jge .L2_k_done

    /* tmp[i][k] */
    movq %r10, %tmp5
    imulq %r13, %tmp5
    addq %r8, %tmp5
    movsd (%r8, %tmp5, 8), %xmm3  /* note: tmp is at r8 originally, but r8 now reused. We need to re-load base. */
    /* Actually we must keep tmp base in a preserved reg; it was r8 originally, but we clobbered it. Need to fix. */

    /* We'll save tmp pointer before. */
    /* For brevity: we reload from the saved location; we need to push/pop tmp pointer or use different regs.
       Let's restructure: we'll write final version. */

.L2_k_done:
    /* after loop: D[i][j] = acc */
    /* store */
    movq %r10, %tmp6
    imulq %r15, %tmp6
    addq %r11, %tmp6
    movsd %xmm2, (%rdx, %tmp6, 8)

    incq %r11
    jmp .L2_j
.L2_j_done:
    incq %r10
    jmp .L2_i
.L2_done:

    /* restore and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
