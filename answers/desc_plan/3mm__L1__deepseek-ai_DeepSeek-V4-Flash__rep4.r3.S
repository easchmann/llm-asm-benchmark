    .text
    .globl mm3
    .type mm3, @function

mm3:
    /* Save callee-saved regs and align stack */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq  $120, %rsp          /* 6*8 pushes + 120 = 168, so 168 % 16 = 8, not aligned. Need 128 to align. */
    /* Let's do: 6 pushes = 48 bytes, then sub 128 = total 176; 176 % 16 = 0, good. */
    /* We'll redo: push 6 regs, then sub 128. */
    addq $128, %rsp           /* undo to fix */
    subq $128, %rsp

    /* Save arguments */
    movq %rdi, 0(%rsp)        /* ni */
    movq %rsi, 8(%rsp)        /* nj */
    movq %rdx, 16(%rsp)       /* nk */
    movq %rcx, 24(%rsp)       /* nl */
    movq %r8,  32(%rsp)       /* nm */
    movq %r9,  40(%rsp)       /* E */

    /* Load stack args (after pushes+sub, offset = 128 + 48 + 8 = 184? Let's compute:
       entry: [ret] at 0(%rsp). After 6 pushes: rsp-48. Then sub 128: rsp-176.
       So original stack args at (original rsp+8) -> now at (rsp+176+8) = rsp+184.
       A at 184, B at 192, F at 200, C at 208, D at 216, G at 224.
    */
    movq 184(%rsp), %r10      /* A */
    movq 192(%rsp), %r11      /* B */
    movq 200(%rsp), %r12      /* F */
    movq 208(%rsp), %r13      /* C */
    movq 216(%rsp), %r14      /* D */
    movq 224(%rsp), %r15      /* G */

    movq %r10, 48(%rsp)       /* A */
    movq %r11, 56(%rsp)       /* B */
    movq %r12, 64(%rsp)       /* F */
    movq %r13, 72(%rsp)       /* C */
    movq %r14, 80(%rsp)       /* D */
    movq %r15, 88(%rsp)       /* G */

    /* ============ Phase 1: E = A*B ============ */
    /* for i in 0..ni-1 */
    movq $0, %rax
.L1_i:
    movq 0(%rsp), %rbp
    cmpq %rbp, %rax
    jge .L1_done

    /* for j in 0..nj-1 */
    movq $0, %rcx
.L1_j:
    movq 8(%rsp), %rbx
    cmpq %rbx, %rcx
    jge .L1_j_done

    /* compute E[i][j] */
    movq 40(%rsp), %rdi
    movq 8(%rsp), %rsi
    movq %rax, %rdx
    imulq %rsi, %rdx
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r8   /* ptr to E[i][j] */

    xorpd %xmm0, %xmm0        /* accumulator */

    /* for k in 0..nk-1 */
    movq $0, %r9
.L1_k:
    movq 16(%rsp), %rbp
    cmpq %rbp, %r9
    jge .L1_store

    /* A[i][k] */
    movq 48(%rsp), %rdi
    movq 16(%rsp), %rsi
    movq %rax, %rdx
    imulq %rsi, %rdx
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r10
    movsd (%r10), %xmm1

    /* B[k][j] */
    movq 56(%rsp), %rdi
    movq 8(%rsp), %rsi
    movq %r9, %rdx
    imulq %rsi, %rdx
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r10
    movsd (%r10), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    jmp .L1_k

.L1_store:
    movsd %xmm0, (%r8)

    incq %rcx
    jmp .L1_j

.L1_j_done:
    incq %rax
    jmp .L1_i

.L1_done:

    /* ============ Phase 2: F = C*D ============ */
    /* for i in 0..nj-1 */
    movq $0, %rax
.L2_i:
    movq 8(%rsp), %rbp
    cmpq %rbp, %rax
    jge .L2_done

    /* for j in 0..nl-1 */
    movq $0, %rcx
.L2_j:
    movq 24(%rsp), %rbx
    cmpq %rbx, %rcx
    jge .L2_j_done

    /* compute F[i][j] */
    movq 64(%rsp), %rdi
    movq 24(%rsp), %rsi
    movq %rax, %rdx
    imulq %rsi, %rdx
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r8   /* ptr to F[i][j] */

    xorpd %xmm0, %xmm0

    /* for k in 0..nm-1 */
    movq $0, %r9
.L2_k:
    movq 32(%rsp), %rbp
    cmpq %rbp, %r9
    jge .L2_store

    /* C[i][k] */
    movq 72(%rsp), %rdi
    movq 32(%rsp), %rsi
    movq %rax, %rdx
    imulq %rsi, %rdx
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r10
    movsd (%r10), %xmm1

    /* D[k][j] */
    movq 80(%rsp), %rdi
    movq 24(%rsp), %rsi
    movq %r9, %rdx
    imulq %rsi, %rdx
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r10
    movsd (%r10), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    jmp .L2_k

.L2_store:
    movsd %xmm0, (%r8)

    incq %rcx
    jmp .L2_j

.L2_j_done:
    incq %rax
    jmp .L2_i

.L2_done:

    /* ============ Phase 3: G = E*F ============ */
    /* for i in 0..ni-1 */
    movq $0, %rax
.L3_i:
    movq 0(%rsp), %rbp
    cmpq %rbp, %rax
    jge .L3_done

    /* for j in 0..nl-1 */
    movq $0, %rcx
.L3_j:
    movq 24(%rsp), %rbx
    cmpq %rbx, %rcx
    jge .L3_j_done

    /* compute G[i][j] */
    movq 88(%rsp), %rdi
    movq 24(%rsp), %rsi
    movq %rax, %rdx
    imulq %rsi, %rdx
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r8   /* ptr to G[i][j] */

    xorpd %xmm0, %xmm0

    /* for k in 0..nj-1 */
    movq $0, %r9
.L3_k:
    movq 8(%rsp), %rbp
    cmpq %rbp, %r9
    jge .L3_store

    /* E[i][k] */
    movq 40(%rsp), %rdi
    movq 8(%rsp), %rsi
    movq %rax, %rdx
    imulq %rsi, %rdx
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r10
    movsd (%r10), %xmm1

    /* F[k][j] */
    movq 64(%rsp), %rdi
    movq 24(%rsp), %rsi
    movq %r9, %rdx
    imulq %rsi, %rdx
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r10
    movsd (%r10), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    jmp .L3_k

.L3_store:
    movsd %xmm0, (%r8)

    incq %rcx
    jmp .L3_j

.L3_j_done:
    incq %rax
    jmp .L3_i

.L3_done:

    addq $128, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size mm3, . - mm3
