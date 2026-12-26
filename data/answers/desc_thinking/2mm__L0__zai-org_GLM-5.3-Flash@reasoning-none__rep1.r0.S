/* call-id: 239407 */
/*
 * mm2 -- polybench-style 2MM kernel.
 *
 *   tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
 *   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
 *
 * Row-major: A is ni x nk, B is nk x nj, C is nj x nl, D is ni x nl,
 * tmp is ni x nj.  D is updated in place.
 *
 * Strategy: work one row i at a time and vectorize over j (columns):
 *   tmp row i  <- sum_k (alpha*A[i][k]) * B row k
 *   D row i    <- beta * D row i + sum_k tmp[i][k] * C row k
 * AVX (256-bit, 4 doubles) for the body, scalar tails for the remainder
 * so nothing is ever written past the end of a row.
 *
 * GNU assembler, AT&T syntax, System V x86-64.  No calls, AVX/AVX2 only.
 *
 * Register map (callee-saved: rbx, rbp, r12-r15):
 *   rbp = ni, rsi = nj, rdx = nk (phase 1), r13 = nl
 *   r8  = tmp row pointer, r9 = A row pointer (phase 1)
 *   r15 = B base (phase 1) / D base (phase 2), r14 = C base
 *   rdi = i, rbx = k, rax = j, rcx = j vector limit, r10 = B/C row, r11 = D row
 *   xmm0 = alpha (phase 1), xmm1 = beta (phase 2) -- never clobbered early
 */

    .text
    .globl  mm2
    .p2align 4
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* stack args at entry: B=8(%rsp), C=16(%rsp), D=24(%rsp);
       after the six pushes (48 bytes): B=56, C=64, D=72 */
    movq    56(%rsp), %r15          /* r15 = B base */
    movq    64(%rsp), %r14          /* r14 = C base */
    movq    %rcx, %r13              /* r13 = nl */
    movq    %rdi, %rbp              /* rbp = ni */
    /* rsi = nj, rdx = nk, r8 = tmp, r9 = A, xmm0 = alpha, xmm1 = beta */

    xorl    %edi, %edi              /* i = 0 */
    movq    %rsi, %rcx
    andq    $-4, %rcx               /* rcx = nj & ~3 : vector part of j range */
    vpxor   %ymm4, %ymm4, %ymm4     /* constant zero */

    /* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
.Li1_loop:
    movq    %r15, %r10              /* r10 = B row k, reset to base each i */

    /* tmp row i <- 0.0 */
    xorl    %eax, %eax
.Lzero_vec:
    cmpq    %rcx, %rax
    jae     .Lzero_tail
    vmovupd %ymm4, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rsi, %rax
    jae     .Lzero_done
    vmovsd  %xmm4, (%r8,%rax,8)
    addq    $1, %rax
    jmp     .Lzero_tail
.Lzero_done:
    xorl    %ebx, %ebx              /* k = 0 */
.Lk1_loop:
    cmpq    %rdx, %rbx              /* k < nk ? */
    jae     .Lk1_end
    vmulsd  (%r9,%rbx,8), %xmm0, %xmm6      /* s = alpha * A[i][k] */
    vbroadcastsd %xmm6, %ymm5
    xorl    %eax, %eax              /* j = 0 */
.Lj1_vec:
    cmpq    %rcx, %rax
    jae     .Lj1_tail
    vmovupd (%r8,%rax,8), %ymm7             /* tmp[j..j+3] */
    vmovupd (%r10,%rax,8), %ymm2            /* B[k][j..j+3] */
    vmulpd  %ymm5, %ymm2, %ymm2             /* s * B row */
    vaddpd  %ymm2, %ymm7, %ymm7
    vmovupd %ymm7, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj1_vec
.Lj1_tail:
    cmpq    %rsi, %rax
    jae     .Lj1_done
    vmulsd  (%r10,%rax,8), %xmm5, %xmm2     /* s * B[k][j] */
    vaddsd  (%r8,%rax,8), %xmm2, %xmm3      /* tmp[j] + s*B[k][j] */
    vmovsd  %xmm3, (%r8,%rax,8)
    addq    $1, %rax
    jmp     .Lj1_tail
.Lj1_done:
    incq    %rbx
    leaq    (%r10,%rsi,8), %r10             /* next B row */
    jmp     .Lk1_loop
.Lk1_end:
    leaq    (%r8,%rsi,8), %r8               /* next tmp row */
    leaq    (%r9,%rdx,8), %r9               /* next A row */
    incq    %rdi
    cmpq    %rbp, %rdi                      /* i < ni ? */
    jb      .Li1_loop

    /* ---------------- Phase 2: D = beta*D + tmp*C ---------------- */
    movq    %rbp, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    subq    %rax, %r8                       /* r8 = tmp base again */
    movq    72(%rsp), %r15                  /* r15 = D base */
    movq    %r15, %r11                      /* r11 = D row pointer */
    vbroadcastsd %xmm1, %ymm6               /* ymm6 = beta */
    movq    %r13, %rcx
    andq    $-4, %rcx                       /* rcx = nl & ~3 */
    movq    %rbp, %rdi                      /* countdown i = ni */
.Li2_loop:
    movq    %r14, %r10                      /* r10 = C row k, starts at base */

    /* D row i <- beta * D row i */
    xorl    %eax, %eax
.Lscale_vec:
    cmpq    %rcx, %rax
    jae     .Lscale_tail
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
.Lscale_tail:
    cmpq    %r13, %rax
    jae     .Lscale_done
    vmulsd  (%r11,%rax,8), %xmm1, %xmm3     /* beta * D[i][j] */
    vmovsd  %xmm3, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Lscale_tail
.Lscale_done:
    xorl    %ebx, %ebx                      /* k = 0 */
.Lk2_loop:
    cmpq    %rsi, %rbx                      /* k < nj ? */
    jae     .Lk2_end
    vbroadcastsd (%r8,%rbx,8), %ymm5        /* t = tmp[i][k] */
    xorl    %eax, %eax
.Lj2_vec:
    cmpq    %rcx, %rax
    jae     .Lj2_tail
    vmovupd (%r11,%rax,8), %ymm3            /* D[j..j+3] */
    vmovupd (%r10,%rax,8), %ymm2            /* C[k][j..j+3] */
    vmulpd  %ymm5, %ymm2, %ymm2             /* t * C row */
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lj2_vec
.Lj2_tail:
    cmpq    %r13, %rax
    jae     .Lj2_done
    vmulsd  (%r10,%rax,8), %xmm5, %xmm2     /* t * C[k][j] */
    vaddsd  (%r11,%rax,8), %xmm2, %xmm3     /* D[j] + t*C[k][j] */
    vmovsd  %xmm3, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Lj2_tail
.Lj2_done:
    incq    %rbx
    leaq    (%r10,%r13,8), %r10             /* next C row */
    jmp     .Lk2_loop
.Lk2_end:
    leaq    (%r11,%r13,8), %r11             /* next D row */
    leaq    (%r8,%rsi,8), %r8               /* next tmp row */
    decq    %rdi
    jnz     .Li2_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
