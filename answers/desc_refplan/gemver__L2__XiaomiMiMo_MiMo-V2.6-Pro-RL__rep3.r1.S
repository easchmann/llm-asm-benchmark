/*  gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
 *
 *  A = A + u1 v1^T + u2 v2^T
 *  x = x + beta A^T y + z
 *  w = w + alpha A x
 *
 *  System V AMD64 ABI:
 *    rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
 *    stack: w, x, y, z
 *
 *  AVX (256-bit) vector loops with scalar tails; no calls.
 */

    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* 5 pushes: the 9th..12th arguments are now at 48/56/64/72(%rsp) */
    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* r15 = n & ~3 : # of vectorised columns */

    vpbroadcastq %xmm0, %ymm0       /* alpha in all lanes (low lane = alpha) */
    vpbroadcastq %xmm1, %ymm1       /* beta  in all lanes (low lane = beta)  */

    /* ================= 1) A += u1 v1^T + u2 v2^T ================= */
    movq    %rsi, %r13              /* pointer to current row of A */
    xorq    %r14, %r14              /* row index i */
.La_row:
    cmpq    %rdi, %r14
    jge     .La_done

    vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm3    /* u2[i] */

    xorl    %eax, %eax              /* column index j */
.La_vec:
    cmpq    %r15, %rax
    jge     .La_tail
    vmovupd (%rcx,%rax,8), %ymm4        /* v1[j] */
    vmulpd  %ymm2, %ymm4, %ymm4         /* u1[i]*v1[j] */
    vmovupd (%r13,%rax,8), %ymm5        /* A[i][j] */
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovupd (%r9,%rax,8), %ymm6         /* v2[j] */
    vmulpd  %ymm3, %ymm6, %ymm6         /* u2[i]*v2[j] */
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .La_vec

.La_tail:
    cmpq    %rdi, %rax
    jge     .La_next
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4         /* u1[i]*v1[j] */
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm5
    vmovsd  (%r9,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6         /* u2[i]*v2[j] */
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .La_tail

.La_next:
    incq    %r14
    leaq    (%r13,%rdi,8), %r13         /* next row of A */
    jmp     .La_row
.La_done:

    /* ================= 2) x += beta * A^T y ===================== */
    movq    %rsi, %r13
    xorq    %r14, %r14              /* row index r of A (column index of A^T) */
.Lx_row:
    cmpq    %rdi, %r14
    jge     .Lx_done

    vbroadcastsd (%rbx,%r14,8), %ymm2   /* y[r] */
    vmulpd  %ymm1, %ymm2, %ymm2         /* t = beta * y[r] (all lanes) */

    xorl    %eax, %eax
.Lx_vec:
    cmpq    %r15, %rax
    jge     .Lx_tail
    vmovupd (%r13,%rax,8), %ymm4        /* A[r][c] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r11,%rax,8), %ymm5        /* x[c] */
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lx_vec

.Lx_tail:
    cmpq    %rdi, %rax
    jge     .Lx_next
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r11,%rax,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .Lx_tail

.Lx_next:
    incq    %r14
    leaq    (%r13,%rdi,8), %r13
    jmp     .Lx_row
.Lx_done:

    /* ================= 3) x += z ================================ */
    xorl    %eax, %eax
.Lz_vec:
    cmpq    %r15, %rax
    jge     .Lz_tail
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lz_vec

.Lz_tail:
    cmpq    %rdi, %rax
    jge     .Lz_done
    vmovsd  (%r11,%rax,8), %xmm2
    vaddsd  (%r12,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lz_tail
.Lz_done:

    /* ================= 4) w += alpha * A x ====================== */
    movq    %rsi, %r13
    xorq    %r14, %r14              /* row index i */
.Lw_row:
    cmpq    %rdi, %r14
    jge     .Lw_done

    vxorpd  %ymm4, %ymm4, %ymm4     /* vector accumulator */
    vxorpd  %ymm5, %ymm5, %ymm5     /* scalar-tail accumulator */
    xorl    %eax, %eax

.Lw_vec:
    cmpq    %r15, %rax
    jge     .Lw_stail
    vmovupd (%r13,%rax,8), %ymm2        /* A[i][j] */
    vmovupd (%r11,%rax,8), %ymm3        /* x[j] */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $4, %rax
    jmp     .Lw_vec

.Lw_stail:
    cmpq    %rdi, %rax
    jge     .Lw_reduce
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  (%r11,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    incq    %rax
    jmp     .Lw_stail

.Lw_reduce:
    vextractf128 $1, %ymm4, %xmm6       /* high half */
    vaddpd  %xmm6, %xmm4, %xmm4         /* [x0+x2, x1+x3] */
    vhaddpd %xmm4, %xmm4, %xmm4         /* dot = (x0+x2)+(x1+x3) in lane 0 */
    vaddsd  %xmm5, %xmm4, %xmm4         /* plus scalar tail */
    vmulsd  %xmm0, %xmm4, %xmm4         /* alpha * dot */
    vmovsd  (%r10,%r14,8), %xmm6        /* w[i] */
    vaddsd  %xmm6, %xmm4, %xmm6
    vmovsd  %xmm6, (%r10,%r14,8)
    incq    %r14
    leaq    (%r13,%rdi,8), %r13
    jmp     .Lw_row
.Lw_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
