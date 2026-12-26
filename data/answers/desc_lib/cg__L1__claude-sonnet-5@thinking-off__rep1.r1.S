/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV x86-64 calling convention:
 *   rdi = nx
 *   rsi = ny
 *   rdx = nz
 *   rcx = iters
 *   r8  = b
 *   r9  = x
 *   stack: work   at 16(%rbp) after standard "pushq %rbp; movq %rsp,%rbp" prologue
 *
 * work layout: three arrays of n = nx*ny*nz doubles each:
 *   r_vec = work + 0*n
 *   p_vec = work + 1*n
 *   q_vec = work + 2*n
 *
 * A(u)[i,j,k] = 6*u[i,j,k] - u[i-1,j,k] - u[i+1,j,k]
 *               - u[i,j-1,k] - u[i,j+1,k] - u[i,j,k-1] - u[i,j,k+1]
 * (neighbours outside grid are omitted)
 */

    .text
    .globl cg
    .type cg,@function

/*
 * applyA: computes dst = A(src)
 *
 * Fixed registers used throughout cg (preserved across the call):
 *   r12 = nx
 *   r13 = ny
 *   r14 = nz
 *   r15 = n = nx*ny*nz  (total points)
 *   rbx = ny*nz (stride for i)
 *
 * applyA arguments:
 *   rdi = src pointer
 *   rsi = dst pointer
 * clobbers: rax, rcx, rdx, r8, r9, r10, r11, xmm0-xmm5
 */
applyA:
    xorq    %r8, %r8            /* i = 0 */
.La_i_loop:
    cmpq    %r12, %r8
    jge     .La_i_done

    xorq    %r9, %r9            /* j = 0 */
.La_j_loop:
    cmpq    %r13, %r9
    jge     .La_j_done

    /* base index for (i,j,0) = (i*ny + j)*nz */
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    imulq   %r14, %rax          /* rax = base index */

    xorq    %r10, %r10          /* k = 0 */
.La_k_loop:
    cmpq    %r14, %r10
    jge     .La_k_done

    movq    %rax, %r11
    addq    %r10, %r11          /* idx = base + k */

    /* load center value * 6 */
    movsd   (%rdi,%r11,8), %xmm0
    movsd   %xmm0, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm5, %xmm1        /* xmm1 = 6*center */

    /* i-1 */
    testq   %r8, %r8
    jz      .La_skip_im1
    movq    %r11, %rdx
    subq    %rbx, %rdx
    movsd   (%rdi,%rdx,8), %xmm2
    subsd   %xmm2, %xmm1
.La_skip_im1:

    /* i+1 */
    movq    %r8, %rdx
    incq    %rdx
    cmpq    %r12, %rdx
    jge     .La_skip_ip1
    movq    %r11, %rdx
    addq    %rbx, %rdx
    movsd   (%rdi,%rdx,8), %xmm2
    subsd   %xmm2, %xmm1
.La_skip_ip1:

    /* j-1 */
    testq   %r9, %r9
    jz      .La_skip_jm1
    movq    %r11, %rdx
    subq    %r14, %rdx
    movsd   (%rdi,%rdx,8), %xmm2
    subsd   %xmm2, %xmm1
.La_skip_jm1:

    /* j+1 */
    movq    %r9, %rdx
    incq    %rdx
    cmpq    %r13, %rdx
    jge     .La_skip_jp1
    movq    %r11, %rdx
    addq    %r14, %rdx
    movsd   (%rdi,%rdx,8), %xmm2
    subsd   %xmm2, %xmm1
.La_skip_jp1:

    /* k-1 */
    testq   %r10, %r10
    jz      .La_skip_km1
    movq    %r11, %rdx
    decq    %rdx
    movsd   (%rdi,%rdx,8), %xmm2
    subsd   %xmm2, %xmm1
.La_skip_km1:

    /* k+1 */
    movq    %r10, %rdx
    incq    %rdx
    cmpq    %r14, %rdx
    jge     .La_skip_kp1
    movq    %r11, %rdx
    incq    %rdx
    movsd   (%rdi,%rdx,8), %xmm2
    subsd   %xmm2, %xmm1
.La_skip_kp1:

    movsd   %xmm1, (%rsi,%r11,8)

    incq    %r10
    jmp     .La_k_loop
.La_k_done:

    incq    %r9
    jmp     .La_j_loop
.La_j_done:

    incq    %r8
    jmp     .La_i_loop
.La_i_done:
    ret

/* ===================================================================== */

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* 5 pushes (rbp counts separately) -> rsp currently = rbp - 40,
       which is 8 mod 16 (rbp was 16-aligned at entry per SysV,
       since caller's call pushed return addr making rsp 8 mod 16,
       then our pushq %rbp made it 16-aligned again at the "movq %rsp,%rbp" point).
       After 5 more pushes (40 bytes), alignment is still 16-aligned - 40 = ...
       We'll just allocate scratch space and ensure 16-byte alignment before any
       (we don't call externals so strict ABI alignment for 'call' isn't required
       beyond our own applyA, which doesn't need SSE-call alignment itself). */

    /* work pointer is the 7th argument, passed on the stack.
       At entry (before our prologue) it was at 8(%rsp_caller) relative to
       the return address; after "pushq %rbp; movq %rsp,%rbp" it is at 16(%rbp). */
    movq    16(%rbp), %r10     /* r10 = work pointer */

    /* Save incoming register arguments into fixed registers */
    movq    %rdi, %r12         /* nx */
    movq    %rsi, %r13         /* ny */
    movq    %rdx, %r14         /* nz */
    /* rcx = iters, r8 = b, r9 = x -- need to stash before we clobber */

    /* allocate scratch space on stack for locals (keep 16-byte alignment) */
    subq    $96, %rsp
    /* layout (relative to rsp):
       0  : b
       8  : x
       16 : work
       24 : iters
       32 : n
       40 : rr (double)
       48 : alpha (double)
       56 : r_ptr
       64 : p_ptr
       72 : q_ptr
       80,88: padding
    */
    movq    %r8, 0(%rsp)        /* b */
    movq    %r9, 8(%rsp)        /* x */
    movq    %r10, 16(%rsp)      /* work */
    movq    %rcx, 24(%rsp)      /* iters */

    movq    %r12, %r15
    imulq   %r13, %r15
    imulq   %r14, %r15          /* r15 = n */
    movq    %r15, 32(%rsp)

    movq    %r13, %rbx
    imulq   %r14, %rbx          /* rbx = ny*nz */

    movq    %r10, %rax          /* r_vec */
    movq    %rax, 56(%rsp)
    leaq    (%r10,%r15,8), %rax /* p_vec = work + n */
    movq    %rax, 64(%rsp)
    leaq    (%rax,%r15,8), %rax /* q_vec = work + 2n */
    movq    %rax, 72(%rsp)

    /* r = b - A(x) :  first compute A(x) into q_vec (temp), then r = b - q_vec */
    movq    8(%rsp), %rdi       /* x */
    movq    72(%rsp), %rsi      /* q_vec as temp for A(x) */
    call    applyA

    movq    0(%rsp), %r8        /* b */
    movq    72(%rsp), %r9       /* Ax (in q_vec) */
    movq    56(%rsp), %r10      /* r_vec */
    movq    32(%rsp), %rcx
    xorq    %rax, %rax
.Lrinit_loop:
    cmpq    %rcx, %rax
    jge     .Lrinit_done
    movsd   (%r8,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    jmp     .Lrinit_loop
.Lrinit_done:

    /* p = r  (copy) */
    movq    56(%rsp), %rsi      /* r_vec */
    movq    64(%rsp), %rdi      /* p_vec */
    movq    32(%rsp), %rcx
    xorq    %rax, %rax
.Lpcopy_loop:
    cmpq    %rcx, %rax
    jge     .Lpcopy_done
    movsd   (%rsi,%rax,8), %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lpcopy_loop
.Lpcopy_done:

    /* rr = r.r */
    movq    56(%rsp), %rsi
    movq    32(%rsp), %rcx
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Lrr_loop:
    cmpq    %rcx, %rax
    jge     .Lrr_done
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lrr_loop
.Lrr_done:
    movsd   %xmm0, 40(%rsp)     /* rr */

    movq    24(%rsp), %rcx      /* iters counter */
.Literloop:
    cmpq    $0, %rcx
    jle     .Literdone

    /* q = A(p) */
    movq    64(%rsp), %rdi      /* p */
    movq    72(%rsp), %rsi      /* q */
    call    applyA

    /* pq = p.q */
    movq    64(%rsp), %rsi
    movq    72(%rsp), %rdx
    movq    32(%rsp), %r8
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Lpq_loop:
    cmpq    %r8, %rax
    jge     .Lpq_done
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lpq_loop
.Lpq_done:
    /* alpha = rr / pq */
    movsd   40(%rsp), %xmm1     /* rr */
    divsd   %xmm0, %xmm1        /* xmm1 = alpha */
    movsd   %xmm1, 48(%rsp)     /* store alpha */

    /* x = x + alpha*p ; r = r - alpha*q */
    movq    8(%rsp), %rdi       /* x */
    movq    64(%rsp), %rsi      /* p */
    movq    56(%rsp), %rdx      /* r */
    movq    72(%rsp), %r8       /* q */
    movq    32(%rsp), %r9
    movsd   48(%rsp), %xmm1     /* alpha, keep in xmm1 across loop */
    xorq    %rax, %rax
.Lupdate_loop:
    cmpq    %r9, %rax
    jge     .Lupdate_done
    movsd   (%rdi,%rax,8), %xmm2    /* x[i] */
    movsd   (%rsi,%rax,8), %xmm3    /* p[i] */
    mulsd   %xmm1, %xmm3             /* alpha*p[i] */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdi,%rax,8)

    movsd   (%rdx,%rax,8), %xmm2    /* r[i] */
    movsd   (%r8,%rax,8), %xmm3     /* q[i] */
    mulsd   %xmm1, %xmm3             /* alpha*q[i] */
    subsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lupdate_loop
.Lupdate_done:

    /* rr_new = r.r */
    movq    56(%rsp), %rsi
    movq    32(%rsp), %r9
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Lrrnew_loop:
    cmpq    %r9, %rax
    jge     .Lrrnew_done
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    jmp     .Lrrnew_loop
.Lrrnew_done:
    /* xmm0 = rr_new */

    /* beta = rr_new / rr */
    movsd   40(%rsp), %xmm1     /* old rr */
    movsd   %xmm0, %xmm4        /* keep rr_new */
    divsd   %xmm1, %xmm4        /* xmm4 = beta */

    /* p = r + beta*p */
    movq    56(%rsp), %rsi      /* r */
    movq    64(%rsp), %rdi      /* p */
    movq    32(%rsp), %r9
    xorq    %rax, %rax
.Lpupdate_loop:
    cmpq    %r9, %rax
    jge     .Lpupdate_done
    movsd   (%rdi,%rax,8), %xmm2    /* p[i] */
    mulsd   %xmm4, %xmm2             /* beta*p[i] */
    movsd   (%rsi,%rax,8), %xmm3    /* r[i] */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lpupdate_loop
.Lpupdate_done:

    /* rr = rr_new */
    movsd   %xmm0, 40(%rsp)

    decq    %rcx
    jmp     .Literloop
.Literdone:

    movsd   40(%rsp), %xmm0     /* return value */

    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg,.-cg
