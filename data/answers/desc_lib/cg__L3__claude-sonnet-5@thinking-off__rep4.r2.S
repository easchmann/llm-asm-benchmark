/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 */
    .text
    .globl cg
    .type cg,@function
cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* 7th argument (work) is at entry_rsp+8; after 6 pushes rsp = entry_rsp-48 */
    movq    56(%rsp), %rax     /* rax = work */

    /* locals: 0:iters 8:x 16:r 24:p 32:ap 40:itercount  (48 bytes, aligned) */
    subq    $48, %rsp

    movq    %rdi, %rbx         /* nx */
    movq    %rsi, %r12         /* ny */
    movq    %rdx, %r13         /* nz */
    movq    %r8,  %r15         /* b pointer */

    movq    %rcx, 0(%rsp)      /* iters */
    movq    %r9,  8(%rsp)      /* x pointer */

    /* n = nx*ny*nz */
    movq    %rbx, %r14
    imulq   %r12, %r14
    imulq   %r13, %r14         /* r14 = n */

    movq    %rax, 16(%rsp)      /* r = work */
    movq    %r14, %rcx
    leaq    (%rax,%rcx,8), %rdx
    movq    %rdx, 24(%rsp)      /* p = work + n */
    leaq    (%rdx,%rcx,8), %rdx
    movq    %rdx, 32(%rsp)      /* ap = work + 2n */

    /* Step 1: compute A*x into ap, using x */
    movq    8(%rsp), %rdi        /* in = x */
    movq    32(%rsp), %rsi       /* out = ap */
    call    apply_laplacian

    /* r = b - ap ; p = r */
    movq    %r14, %rcx
    xorq    %rax, %rax
    movq    %r15, %r8            /* b */
    movq    16(%rsp), %r9        /* r */
    movq    32(%rsp), %r10       /* ap */
    movq    24(%rsp), %r11       /* p */
.init_r_loop:
    cmpq    %rcx, %rax
    jge     .init_r_done
    movsd   (%r8,%rax,8), %xmm0
    movsd   (%r10,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%rax,8)
    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .init_r_loop
.init_r_done:

    /* rr = r.r */
    movq    16(%rsp), %rdi
    movq    16(%rsp), %rsi
    call    dotprod
    movsd   %xmm0, %xmm8        /* xmm8 = rr, persistent across calls */

    movq    0(%rsp), %rax
    testq   %rax, %rax
    jz      .loop_done

    movq    $0, 40(%rsp)         /* iteration counter on stack */
.iter_loop:
    movq    40(%rsp), %rax
    cmpq    0(%rsp), %rax
    jge     .loop_done

    /* ap = A p */
    movq    24(%rsp), %rdi
    movq    32(%rsp), %rsi
    call    apply_laplacian

    /* pap = p . ap */
    movq    24(%rsp), %rdi
    movq    32(%rsp), %rsi
    call    dotprod
    /* xmm0 = pap */
    movsd   %xmm8, %xmm1
    divsd   %xmm0, %xmm1        /* alpha = rr / pap */
    movsd   %xmm1, %xmm9        /* alpha persistent */

    /* x += alpha*p ; r -= alpha*ap */
    movq    %r14, %rcx
    xorq    %rax, %rax
    movq    8(%rsp), %r8         /* x */
    movq    24(%rsp), %r10       /* p */
    movq    16(%rsp), %r11       /* r */
    movq    32(%rsp), %rdx       /* ap */
.update_loop:
    cmpq    %rcx, %rax
    jge     .update_done
    movsd   (%r10,%rax,8), %xmm2  /* p[i] */
    mulsd   %xmm9, %xmm2          /* alpha*p[i] */
    movsd   (%r8,%rax,8), %xmm3   /* x[i] */
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%rax,8)

    movsd   (%rdx,%rax,8), %xmm4  /* ap[i] */
    mulsd   %xmm9, %xmm4          /* alpha*ap[i] */
    movsd   (%r11,%rax,8), %xmm5  /* r[i] */
    subsd   %xmm4, %xmm5
    movsd   %xmm5, (%r11,%rax,8)

    incq    %rax
    jmp     .update_loop
.update_done:

    /* new rr */
    movq    16(%rsp), %rdi
    movq    16(%rsp), %rsi
    call    dotprod
    /* xmm0 = rr_new */
    movsd   %xmm0, %xmm10
    movsd   %xmm10, %xmm1
    divsd   %xmm8, %xmm1         /* beta = rr_new / rr_old */
    movsd   %xmm1, %xmm9         /* beta persistent */
    movsd   %xmm10, %xmm8        /* rr = rr_new */

    /* p = r + beta*p */
    movq    %r14, %rcx
    xorq    %rax, %rax
    movq    24(%rsp), %r10       /* p */
    movq    16(%rsp), %r11       /* r */
.p_update_loop:
    cmpq    %rcx, %rax
    jge     .p_update_done
    movsd   (%r10,%rax,8), %xmm2
    mulsd   %xmm9, %xmm2
    movsd   (%r11,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r10,%rax,8)
    incq    %rax
    jmp     .p_update_loop
.p_update_done:

    movq    40(%rsp), %rax
    incq    %rax
    movq    %rax, 40(%rsp)
    jmp     .iter_loop

.loop_done:
    movsd   %xmm8, %xmm0          /* return rr */
    addq    $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size cg, .-cg

/*
 * apply_laplacian: out[idx] = 6*in[idx] - sum of up to 6 neighbours
 * Inputs: rdi = in pointer, rsi = out pointer
 * Uses persistent: rbx = nx, r12 = ny, r13 = nz
 * Clobbers: rax,rcx,rdx,r8,r9,r10,r11, xmm0-xmm7
 */
apply_laplacian:
    movq    %rdi, %r8        /* in pointer */
    movq    %rsi, %r9        /* out pointer */

    movq    %r12, %r10
    imulq   %r13, %r10       /* r10 = ny*nz  (stride for i) */

    xorq    %rax, %rax       /* idx = 0 */
    xorq    %rcx, %rcx       /* i = 0 */
.al_i_loop:
    cmpq    %rbx, %rcx
    jge     .al_i_done
    xorq    %rdx, %rdx       /* j = 0 */
.al_j_loop:
    cmpq    %r12, %rdx
    jge     .al_j_done
    xorq    %r11, %r11       /* k = 0 */
.al_k_loop:
    cmpq    %r13, %r11
    jge     .al_k_done

    movsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1     /* xmm1 = 6*center */

    /* neighbour i-1: idx - r10 */
    testq   %rcx, %rcx
    jz      .al_no_im1
    movq    %rax, %rdi
    subq    %r10, %rdi
    movsd   (%r8,%rdi,8), %xmm2
    subsd   %xmm2, %xmm1
.al_no_im1:
    /* neighbour i+1: idx + r10 */
    leaq    1(%rcx), %rdi
    cmpq    %rbx, %rdi
    jge     .al_no_ip1
    movq    %rax, %rdi
    addq    %r10, %rdi
    movsd   (%r8,%rdi,8), %xmm2
    subsd   %xmm2, %xmm1
.al_no_ip1:
    /* neighbour j-1: idx - nz */
    testq   %rdx, %rdx
    jz      .al_no_jm1
    movq    %rax, %rdi
    subq    %r13, %rdi
    movsd   (%r8,%rdi,8), %xmm2
    subsd   %xmm2, %xmm1
.al_no_jm1:
    /* neighbour j+1: idx + nz */
    leaq    1(%rdx), %rdi
    cmpq    %r12, %rdi
    jge     .al_no_jp1
    movq    %rax, %rdi
    addq    %r13, %rdi
    movsd   (%r8,%rdi,8), %xmm2
    subsd   %xmm2, %xmm1
.al_no_jp1:
    /* neighbour k-1: idx - 1 */
    testq   %r11, %r11
    jz      .al_no_km1
    leaq    -1(%rax), %rdi
    movsd   (%r8,%rdi,8), %xmm2
    subsd   %xmm2, %xmm1
.al_no_km1:
    /* neighbour k+1: idx + 1 */
    leaq    1(%r11), %rdi
    cmpq    %r13, %rdi
    jge     .al_no_kp1
    leaq    1(%rax), %rdi
    movsd   (%r8,%rdi,8), %xmm2
    subsd   %xmm2, %xmm1
.al_no_kp1:

    movsd   %xmm1, (%r9,%rax,8)

    incq    %rax
    incq    %r11
    jmp     .al_k_loop
.al_k_done:
    incq    %rdx
    jmp     .al_j_loop
.al_j_done:
    incq    %rcx
    jmp     .al_i_loop
.al_i_done:
    ret

/*
 * dotprod: computes sum over n elements of in1[i]*in2[i]
 * Inputs: rdi = ptr1, rsi = ptr2
 * Uses persistent: r14 = n
 * Returns result in xmm0.
 * Clobbers: rax,rcx, xmm0,xmm1,xmm2
 */
dotprod:
    xorq    %rax, %rax
    xorpd   %xmm0, %xmm0
    movq    %r14, %rcx
.dp_loop:
    cmpq    %rcx, %rax
    jge     .dp_done
    movsd   (%rdi,%rax,8), %xmm1
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .dp_loop
.dp_done:
    ret
