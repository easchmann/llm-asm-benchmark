.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load stack arguments: B, C, D */
    movq 56(%rsp), %r10      /* B */
    movq 64(%rsp), %r11      /* C */
    movq 72(%rsp), %r12      /* D */

    /* Registers:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl
       r8 = tmp, r9 = A
       r10 = B, r11 = C, r12 = D
       xmm0 = alpha, xmm1 = beta
    */

    /* Broadcast beta to ymm3 for phase 2 */
    vbroadcastsd %xmm1, %ymm3

    /* ==================== Phase 1: tmp = alpha * A * B ==================== */
    /* tmp is ni x nj, row stride = 8*nj bytes */
    /* A is ni x nk, row stride = 8*nk bytes */
    /* B is nk x nj, row stride = 8*nj bytes */

    /* r13 = pointer to current row of tmp */
    movq %r8, %r13
    /* r14 = pointer to current row of A */
    movq %r9, %r14
    /* rbx = i loop counter */
    xorq %rbx, %rbx

.L_i_loop_phase1:
    cmpq %rdi, %rbx
    jge .L_i_loop_phase1_done

    /* Zero the current row of tmp (nj elements) */
    /* Vector part: nj & -4 */
    movq %rsi, %rax
    andq $-4, %rax            /* rax = nj & -4 */
    movq %rax, %r9            /* save vector limit in r9 */
    testq %rax, %rax
    jz .L_zero_scalar_phase1
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax
.L_zero_vec_phase1:
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_zero_vec_phase1
.L_zero_scalar_phase1:
    movq %rsi, %rax
    subq %r9, %rax            /* rax = nj - (nj & -4) = remainder */
    jz .L_zero_done_phase1
    leaq (%r13,%r9,8), %rdi   /* rdi = start of scalar part */
    xorq %rdx, %rdx
.L_zero_scalar_loop_phase1:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .L_zero_scalar_loop_phase1
.L_zero_done_phase1:

    /* Loop over k (0..nk-1) */
    xorq %rbp, %rbp           /* k = 0 */
    /* r15 will point to current row of B */
.L_k_loop_phase1:
    cmpq %rdx, %rbp
    jge .L_k_loop_phase1_done

    /* Compute s = alpha * A[i][k] */
    vmovsd (%r14,%rbp,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2 /* broadcast s to ymm2 */

    /* r15 = pointer to row k of B */
    leaq (%r10,%rbp,8), %r15
    /* Multiply by nj to get row stride? Wait: B is nk x nj, row stride is 8*nj.
       So row k starts at B + k * (nj*8). We have r10 = B, rbp = k.
       We need to multiply rbp by nj? But nj is in rsi. We can compute offset as rbp * rsi * 8.
       Better: precompute row stride in bytes for B? We can keep r15 as base of B and index by k*nj.
       Since we are in k loop, we can compute r15 = r10 + k * (nj*8) each iteration.
       Let's compute once per k: r15 = r10 + rbp * rsi * 8.
       We'll do: movq %rbp, %rax; imulq %rsi, %rax; leaq (%r10,%rax,8), %r15.
    */
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%r10,%rax,8), %r15

    /* Vector loop over j (0..nj-1 step 4) */
    xorq %rax, %rax
    cmpq %r9, %rax
    jge .L_j_scalar_phase1
.L_j_vec_phase1:
    vmovupd (%r15,%rax,8), %ymm4   /* load 4 elements of B[k][j] */
    vmulpd %ymm2, %ymm4, %ymm4     /* s * B[k][j] */
    vaddpd (%r13,%rax,8), %ymm4, %ymm4 /* tmp[i][j] += ... */
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_j_vec_phase1

    /* Scalar tail for j */
.L_j_scalar_phase1:
    movq %rsi, %rcx
    subq %r9, %rcx                /* rcx = remainder */
    jz .L_j_done_phase1
    leaq (%r13,%r9,8), %rdi       /* tmp + vector_part */
    leaq (%r15,%r9,8), %rsi       /* B + vector_part */
    xorq %rdx, %rdx
.L_j_scalar_loop_phase1:
    vmovsd (%rsi,%rdx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%rdi,%rdx,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rdx,8)
    incq %rdx
    cmpq %rcx, %rdx
    jl .L_j_scalar_loop_phase1
.L_j_done_phase1:

    incq %rbp
    jmp .L_k_loop_phase1
.L_k_loop_phase1_done:

    /* Advance tmp and A row pointers */
    /* tmp row stride = 8*nj */
    movq %rsi, %rax
    salq $3, %rax                 /* 8*nj */
    addq %rax, %r13
    /* A row stride = 8*nk */
    movq %rdx, %rax
    salq $3, %rax                 /* 8*nk */
    addq %rax, %r14

    incq %rbx
    jmp .L_i_loop_phase1
.L_i_loop_phase1_done:

    /* ==================== Phase 2: D = beta * D + tmp * C ==================== */
    /* D is ni x nl, row stride = 8*nl */
    /* tmp is ni x nj, row stride = 8*nj */
    /* C is nj x nl, row stride = 8*nl */

    /* r13 = pointer to current row of tmp (reset to tmp) */
    movq %r8, %r13
    /* r14 = pointer to current row of D */
    movq %r12, %r14
    /* rbx = i loop counter */
    xorq %rbx, %rbx

    /* Precompute nl & -4 for vector limit */
    movq %rcx, %rax
    andq $-4, %rax
    movq %rax, %r9                /* r9 = nl & -4 */

.L_i_loop_phase2:
    cmpq %rdi, %rbx
    jge .L_i_loop_phase2_done

    /* Scale current row of D by beta */
    /* Vector part */
    testq %r9, %r9
    jz .L_scale_scalar_phase2
    xorq %rax, %rax
.L_scale_vec_phase2:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_scale_vec_phase2
.L_scale_scalar_phase2:
    movq %rcx, %rax
    subq %r9, %rax                /* remainder */
    jz .L_scale_done_phase2
    leaq (%r14,%r9,8), %rdi
    xorq %rdx, %rdx
.L_scale_scalar_loop_phase2:
    vmovsd (%rdi,%rdx,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .L_scale_scalar_loop_phase2
.L_scale_done_phase2:

    /* Loop over j (0..nj-1) */
    xorq %rbp, %rbp               /* j = 0 */
.L_j_loop_phase2:
    cmpq %rsi, %rbp
    jge .L_j_loop_phase2_done

    /* Broadcast tmp[i][j] */
    vmovsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* r15 = pointer to row j of C */
    movq %rbp, %rax
    imulq %rcx, %rax              /* j * nl */
    leaq (%r11,%rax,8), %r15

    /* Vector loop over l (0..nl-1 step 4) */
    xorq %rax, %rax
    cmpq %r9, %rax
    jge .L_l_scalar_phase2
.L_l_vec_phase2:
    vmovupd (%r15,%rax,8), %ymm4   /* load C[j][l] */
    vmulpd %ymm2, %ymm4, %ymm4     /* tmp[i][j] * C[j][l] */
    vaddpd (%r14,%rax,8), %ymm4, %ymm4 /* D[i][l] += ... */
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_l_vec_phase2

    /* Scalar tail for l */
.L_l_scalar_phase2:
    movq %rcx, %rdx
    subq %r9, %rdx                /* remainder */
    jz .L_l_done_phase2
    leaq (%r14,%r9,8), %rdi       /* D + vector_part */
    leaq (%r15,%r9,8), %rsi       /* C + vector_part */
    xorq %rax, %rax
.L_l_scalar_loop_phase2:
    vmovsd (%rsi,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%rdi,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rax,8)
    incq %rax
    cmpq %rdx, %rax
    jl .L_l_scalar_loop_phase2
.L_l_done_phase2:

    incq %rbp
    jmp .L_j_loop_phase2
.L_j_loop_phase2_done:

    /* Advance tmp and D row pointers */
    /* tmp row stride = 8*nj */
    movq %rsi, %rax
    salq $3, %rax
    addq %rax, %r13
    /* D row stride = 8*nl */
    movq %rcx, %rax
    salq $3, %rax
    addq %rax, %r14

    incq %rbx
    jmp .L_i_loop_phase2
.L_i_loop_phase2_done:

    /* Epilogue */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm2, .-mm2
