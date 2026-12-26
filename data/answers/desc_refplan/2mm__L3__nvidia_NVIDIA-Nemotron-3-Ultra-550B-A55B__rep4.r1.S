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

    /* Save size arguments to stack (32 bytes) */
    subq $32, %rsp
    movq %rdi, 0(%rsp)       /* ni */
    movq %rsi, 8(%rsp)       /* nj */
    movq %rdx, 16(%rsp)      /* nk */
    movq %rcx, 24(%rsp)      /* nl */

    /* Registers:
       r8 = tmp, r9 = A
       r10 = B, r11 = C, r12 = D
       xmm0 = alpha, xmm1 = beta
       Stack: 0=ni, 8=nj, 16=nk, 24=nl
    */

    /* Broadcast beta to ymm3 for phase 2 */
    vbroadcastsd %xmm1, %ymm3

    /* Precompute nj & -4 for vector loops */
    movq 8(%rsp), %rax       /* nj */
    andq $-4, %rax
    movq %rax, %r9           /* r9 = nj_vec */

    /* ==================== Phase 1: tmp = alpha * A * B ==================== */
    /* r13 = pointer to current row of tmp */
    movq %r8, %r13
    /* r14 = pointer to current row of A */
    movq %r9, %r14           /* A base (r9 was A, now nj_vec) */
    /* rbx = i loop counter */
    xorq %rbx, %rbx

.L_i_loop_phase1:
    cmpq 0(%rsp), %rbx       /* ni */
    jge .L_i_loop_phase1_done

    /* Zero the current row of tmp (nj elements) */
    /* Vector part: nj_vec */
    testq %r9, %r9
    jz .L_zero_scalar_phase1
    vxorpd %ymm4, %ymm4, %ymm4    /* use ymm4 for zero, preserve alpha in xmm0 */
    xorq %rax, %rax
.L_zero_vec_phase1:
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_zero_vec_phase1
.L_zero_scalar_phase1:
    movq 8(%rsp), %rax       /* nj */
    subq %r9, %rax           /* rax = remainder */
    jz .L_zero_done_phase1
    leaq (%r13,%r9,8), %rdi  /* rdi = start of scalar part */
    xorq %rdx, %rdx
.L_zero_scalar_loop_phase1:
    vxorpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .L_zero_scalar_loop_phase1
.L_zero_done_phase1:

    /* Loop over k (0..nk-1) */
    xorq %rbp, %rbp           /* k = 0 */
.L_k_loop_phase1:
    cmpq 16(%rsp), %rbp      /* nk */
    jge .L_k_loop_phase1_done

    /* Compute s = alpha * A[i][k] */
    vmovsd (%r14,%rbp,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2 /* broadcast s to ymm2 */

    /* r15 = pointer to row k of B */
    movq %rbp, %rax
    imulq 8(%rsp), %rax      /* k * nj */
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
    movq 8(%rsp), %rcx       /* nj */
    subq %r9, %rcx           /* rcx = remainder */
    jz .L_j_done_phase1
    leaq (%r13,%r9,8), %rdi  /* tmp + vector_part */
    leaq (%r15,%r9,8), %rsi  /* B + vector_part */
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
    movq 8(%rsp), %rax
    salq $3, %rax            /* 8*nj */
    addq %rax, %r13
    /* A row stride = 8*nk */
    movq 16(%rsp), %rax
    salq $3, %rax            /* 8*nk */
    addq %rax, %r14

    incq %rbx
    jmp .L_i_loop_phase1
.L_i_loop_phase1_done:

    /* ==================== Phase 2: D = beta * D + tmp * C ==================== */
    /* Precompute nl & -4 for vector loops */
    movq 24(%rsp), %rax      /* nl */
    andq $-4, %rax
    movq %rax, %r9           /* r9 = nl_vec */

    /* r13 = pointer to current row of tmp (reset to tmp) */
    movq %r8, %r13
    /* r14 = pointer to current row of D */
    movq %r12, %r14
    /* rbx = i loop counter */
    xorq %rbx, %rbx

.L_i_loop_phase2:
    cmpq 0(%rsp), %rbx       /* ni */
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
    movq 24(%rsp), %rax      /* nl */
    subq %r9, %rax           /* remainder */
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
    xorq %rbp, %rbp          /* j = 0 */
.L_j_loop_phase2:
    cmpq 8(%rsp), %rbp       /* nj */
    jge .L_j_loop_phase2_done

    /* Broadcast tmp[i][j] */
    vmovsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* r15 = pointer to row j of C */
    movq %rbp, %rax
    imulq 24(%rsp), %rax     /* j * nl */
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
    movq 24(%rsp), %rdx      /* nl */
    subq %r9, %rdx           /* remainder */
    jz .L_l_done_phase2
    leaq (%r14,%r9,8), %rdi  /* D + vector_part */
    leaq (%r15,%r9,8), %rsi  /* C + vector_part */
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
    movq 8(%rsp), %rax
    salq $3, %rax
    addq %rax, %r13
    /* D row stride = 8*nl */
    movq 24(%rsp), %rax
    salq $3, %rax
    addq %rax, %r14

    incq %rbx
    jmp .L_i_loop_phase2
.L_i_loop_phase2_done:

    /* Epilogue */
    addq $32, %rsp           /* restore stack for size arguments */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm2, .-mm2
