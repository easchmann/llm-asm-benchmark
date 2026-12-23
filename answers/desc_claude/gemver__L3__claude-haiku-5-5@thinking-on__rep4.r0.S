/* gemver: PolyBench-style GEMVER kernel, SSE2 only.
 *
 *   A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    = x[i] + beta * sum_j A[j][i]*y[j] + z[i]
 *   w[i]    = w[i] + alpha * sum_j A[i][j]*x[j]
 *
 * Arguments (System V):
 *   rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2,
 *   stack: w, x, y, z
 */

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    /* After 6 pushes: w=56(%rsp), x=64(%rsp), y=72(%rsp), z=80(%rsp) */

    movq %rdi, %rbp            /* n */
    movq %rsi, %rbx            /* A */
    movq %rdx, %r12            /* u1 */
    movq %rcx, %r13            /* v1 */
    movq %r8,  %r14            /* u2 */
    movq %r9,  %r15            /* v2 */

    /* ---------- Step 1: A += u1*v1^T + u2*v2^T ---------- */
    xorq %r10, %r10            /* i = 0 */
.Lu_i:
    cmpq %rbp, %r10
    jge  .Lu_done

    movsd (%r12,%r10,8), %xmm2     /* u1[i] */
    unpcklpd %xmm2, %xmm2          /* [u1[i], u1[i]] */
    movsd (%r14,%r10,8), %xmm3     /* u2[i] */
    unpcklpd %xmm3, %xmm3          /* [u2[i], u2[i]] */

    movq %r10, %rax
    imulq %rbp, %rax
    leaq (%rbx,%rax,8), %r11       /* &A[i][0] */

    xorq %rcx, %rcx                /* j = 0 */
    movq %rbp, %rdx
    andq $-2, %rdx                 /* vector limit */
.Lu_jv:
    cmpq %rdx, %rcx
    jge  .Lu_jt
    movupd (%r13,%rcx,8), %xmm4    /* v1[j..j+1] */
    mulpd  %xmm2, %xmm4
    movupd (%r15,%rcx,8), %xmm5    /* v2[j..j+1] */
    mulpd  %xmm3, %xmm5
    movupd (%r11,%rcx,8), %xmm6    /* A[i][j..j+1] */
    addpd  %xmm4, %xmm6
    addpd  %xmm5, %xmm6
    movupd %xmm6, (%r11,%rcx,8)
    addq $2, %rcx
    jmp  .Lu_jv
.Lu_jt:
    cmpq %rbp, %rcx
    jge  .Lu_inext
    movsd (%r13,%rcx,8), %xmm4
    mulsd  %xmm2, %xmm4
    movsd (%r15,%rcx,8), %xmm5
    mulsd  %xmm3, %xmm5
    movsd (%r11,%rcx,8), %xmm6
    addsd  %xmm4, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, (%r11,%rcx,8)
.Lu_inext:
    incq %r10
    jmp  .Lu_i
.Lu_done:

    /* ---------- Step 2: x += beta * A^T * y ; x += z ---------- */
    movq 64(%rsp), %r8             /* x */
    movq 72(%rsp), %r9             /* y */
    unpcklpd %xmm1, %xmm1          /* [beta, beta] */

    xorq %rcx, %rcx                /* j = 0 */
.Lx_j:
    cmpq %rbp, %rcx
    jge  .Lx_z

    movsd (%r9,%rcx,8), %xmm2      /* y[j] */
    unpcklpd %xmm2, %xmm2

    movq %rcx, %rax
    imulq %rbp, %rax
    leaq (%rbx,%rax,8), %r11       /* &A[j][0] */

    xorq %rdx, %rdx                /* i = 0 */
    movq %rbp, %rsi
    andq $-2, %rsi
.Lx_iv:
    cmpq %rsi, %rdx
    jge  .Lx_it
    movupd (%r11,%rdx,8), %xmm3    /* A[j][i..i+1] */
    mulpd  %xmm1, %xmm3            /* * beta */
    mulpd  %xmm2, %xmm3            /* * y[j] */
    movupd (%r8,%rdx,8), %xmm4     /* x[i..i+1] */
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%r8,%rdx,8)
    addq $2, %rdx
    jmp  .Lx_iv
.Lx_it:
    cmpq %rbp, %rdx
    jge  .Lx_jnext
    movsd (%r11,%rdx,8), %xmm3
    mulsd  %xmm1, %xmm3
    mulsd  %xmm2, %xmm3
    movsd (%r8,%rdx,8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r8,%rdx,8)
.Lx_jnext:
    incq %rcx
    jmp  .Lx_j

.Lx_z:
    movq 80(%rsp), %rdx            /* z */
    xorq %rcx, %rcx
.Lz_loop:
    cmpq %rbp, %rcx
    jge  .Lz_done
    movsd (%r8,%rcx,8), %xmm4      /* x[i] */
    addsd (%rdx,%rcx,8), %xmm4     /* + z[i] */
    movsd %xmm4, (%r8,%rcx,8)
    incq %rcx
    jmp  .Lz_loop
.Lz_done:

    /* ---------- Step 3: w += alpha * A * x ---------- */
    movq 56(%rsp), %r9             /* w */
    xorq %r10, %r10                /* i = 0 */
.Lw_i:
    cmpq %rbp, %r10
    jge  .Lw_done

    movq %r10, %rax
    imulq %rbp, %rax
    leaq (%rbx,%rax,8), %r11       /* &A[i][0] */

    pxor %xmm2, %xmm2              /* acc = [0,0] */
    xorq %rcx, %rcx
    movq %rbp, %rsi
    andq $-2, %rsi
.Lw_jv:
    cmpq %rsi, %rcx
    jge  .Lw_jh
    movupd (%r11,%rcx,8), %xmm3    /* A[i][j..j+1] */
    movupd (%r8,%rcx,8), %xmm4     /* x[j..j+1] */
    mulpd  %xmm4, %xmm3
    addpd  %xmm3, %xmm2
    addq $2, %rcx
    jmp  .Lw_jv
.Lw_jh:
    movapd %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3          /* high lane -> low */
    addsd  %xmm3, %xmm2            /* low = partial sum */
    cmpq %rbp, %rcx               /* at most one tail element */
    jge  .Lw_store
    movsd (%r11,%rcx,8), %xmm3
    movsd (%r8,%rcx,8), %xmm4
    mulsd  %xmm4, %xmm3
    addsd  %xmm3, %xmm2
.Lw_store:
    mulsd  %xmm0, %xmm2            /* * alpha */
    movsd (%r9,%r10,8), %xmm3      /* w[i] */
    addsd  %xmm2, %xmm3
    movsd  %xmm3, (%r9,%r10,8)
    incq %r10
    jmp  .Lw_i
.Lw_done:

    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
