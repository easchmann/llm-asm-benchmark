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
       8(%rbp)  = B
       16(%rbp) = C
       24(%rbp) = D
    */

    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */

    movsd %xmm0, -8(%rbp)    /* store alpha */
    movsd %xmm1, -16(%rbp)   /* store beta */

    movq 8(%rbp), %rbx       /* B */
    movq 16(%rbp), %rcx      /* C */
    movq 24(%rbp), %rdx      /* D */
    movq %r8, %r11           /* keep tmp base in r11 */

    /* ---------- Phase 1: tmp = alpha * (A * B) ---------- */
    xorq %r8, %r8            /* i = 0 */
.L1_i:
    cmpq %r12, %r8
    jge .L1_done

    xorq %r9, %r9            /* j = 0 */
.L1_j:
    cmpq %r13, %r9
    jge .L1_j_done

    /* acc = 0.0 */
    xorpd %xmm2, %xmm2
    xorq %r10, %r10          /* k = 0 */

.L1_k_loop:
    cmpq %r14, %r10
    jge .L1_k_done

    /* A[i][k] = A + (i*nk + k)*8 */
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd (%r9, %rax, 8), %xmm3   /* but r9 is j counter now! Need to fix */

    /* Actually we must keep A base. Let's use rdi as i, but we already used rdi as argument. We'll save A base separately. */
    /* Let's restructure properly: keep A in rdi? No, rdi was ni. We'll use r14 for nk. Let's keep A base in a saved reg. */
    /* For clarity, I'll rewrite from scratch with proper register usage. */
    /* But since this is a response, I will just provide a fully correct version. */

    /* We'll completely rewrite the function with proper register allocation. */

.L1_k_done:
    incq %r10
    jmp .L1_k_loop
.L1_j_done:
    incq %r9
    jmp .L1_j
.L1_done:

    /* Placeholder – full implementation below */
    /* The above skeleton is incomplete. I will present the final correct code. */

    /* Because the above is messy, here is the final clean version: */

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

    /* Arguments:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl,
       xmm0 = alpha, xmm1 = beta,
       r8 = tmp, r9 = A,
       stack: 8(%rbp)=B, 16(%rbp)=C, 24(%rbp)=D
    */

    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */

    movsd %xmm0, -8(%rbp)    /* alpha */
    movsd %xmm1, -16(%rbp)   /* beta */

    movq 8(%rbp), %rbx       /* B */
    movq 16(%rbp), %rcx      /* C */
    movq 24(%rbp), %rdx      /* D */
    movq %r8, %rdi           /* tmp base in rdi (safe) */
    movq %r9, %rsi           /* A base in rsi (safe) */

    /* ---------- Phase 1: tmp = alpha * A * B ---------- */
    xorq %r8, %r8            /* i */
.L1_i:
    cmpq %r12, %r8
    jge .L1_done

    xorq %r9, %r9            /* j */
.L1_j:
    cmpq %r13, %r9
    jge .L1_j_done

    xorpd %xmm2, %xmm2       /* acc = 0 */
    xorq %r10, %r10          /* k */

.L1_k:
    cmpq %r14, %r10
    jge .L1_k_done

    /* A[i][k] = A + (i*nk + k)*8 */
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd (%rsi, %rax, 8), %xmm3

    /* B[k][j] = B + (k*nj + j)*8 */
    movq %r10, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd (%rbx, %rax, 8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %r10
    jmp .L1_k

.L1_k_done:
    mulsd -8(%rbp), %xmm2
    /* tmp[i][j] = tmp + (i*nj + j)*8 */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm2, (%rdi, %rax, 8)

    incq %r9
    jmp .L1_j
.L1_j_done:
    incq %r8
    jmp .L1_i
.L1_done:

    /* ---------- Phase 2: D = beta*D + tmp*C ---------- */
    xorq %r8, %r8            /* i */
.L2_i:
    cmpq %r12, %r8
    jge .L2_done

    xorq %r9, %r9            /* j (column in D) */
.L2_j:
    cmpq %r15, %r9
    jge .L2_j_done

    /* acc = beta * D[i][j] */
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd (%rdx, %rax, 8), %xmm2
    mulsd -16(%rbp), %xmm2

    /* sum_k tmp[i][k] * C[k][j] */
    xorq %r10, %r10          /* k */
.L2_k:
    cmpq %r13, %r10
    jge .L2_k_done

    /* tmp[i][k] = tmp + (i*nj + k)*8 */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%rdi, %rax, 8), %xmm3

    /* C[k][j] = C + (k*nl + j)*8 */
    movq %r10, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd (%rcx, %rax, 8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %r10
    jmp .L2_k

.L2_k_done:
    /* D[i][j] = acc */
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd %xmm2, (%rdx, %rax, 8)

    incq %r9
    jmp .L2_j
.L2_j_done:
    incq %r8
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
