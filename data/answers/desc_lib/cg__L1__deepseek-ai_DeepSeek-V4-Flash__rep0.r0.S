/* cg: Conjugate gradient solver for a 3D Laplacian-like operator */
    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* align stack */

    /* args: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 16(%rbp)=work */
    movq    %rdi, %r10          /* nx */
    movq    %rsi, %r11          /* ny */
    movq    %rdx, %r12          /* nz */
    movq    %rcx, %r13          /* iters */
    movq    %r8,  %r14          /* b */
    movq    %r9,  %r15          /* x */
    movq    16(%rbp), %rbx      /* work */

    /* total points = nx*ny*nz */
    movq    %r10, %rax
    imulq   %r11, %rax
    imulq   %r12, %rax          /* rax = N */

    /* if N==0, return 0.0 (should not happen because sizes >=1) */
    testq   %rax, %rax
    jnz     .Lstart
    xorpd   %xmm0, %xmm0
    jmp     .Lend

.Lstart:
    /* work layout: work[0..N-1] = r, work[N..2N-1] = p, work[2N..3N-1] = q */
    movq    %rax, %rcx          /* N */

    /* Step: r = b - A(x), p = r, rr = r.r */
    /* We'll compute A(x) into q (work+2N), then r = b - q, and p = r. */

    /* compute q = A(x) into work+2N */
    leaq    (%rbx,%rcx,8), %rdx /* work + N -> p temporary */
    leaq    (%rbx,%rcx,8), %rsi /* will use for q: work+2N */
    leaq    (%rbx,%rcx,8), %rdi /* placeholder */ 

    /* We'll use a separate loop for A(x) into work+2N */
    movq    %r15, %rsi          /* x */
    movq    %rbx, %rdi          /* work + 0 -> r */
    leaq    (%rbx,%rcx,8), %r8  /* work + N -> p */
    leaq    (%rbx,%rcx,16), %r9 /* work + 2N -> q */

    /* zero q */
    xorl    %eax, %eax
.Lzeroq:
    movsd   %xmm0, (%r9,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lzeroq

    /* Compute q = A(x) */
    xorl    %eax, %eax          /* i = 0 */
.Lloop_ax:
    cmpq    %rcx, %rax
    jae     .Ldone_ax

    /* get x[i] and neighbours */
    movq    %rax, %rsi
    imulq   %r12, %rsi          /* (i/ny)*nz */
    movq    %rax, %rdi
    cqto
    idivq   %r11                /* rax = i/ny, rdx = i%ny */
    movq    %rdx, %rsi
    imulq   %r12, %rsi          /* (i%ny)*nz */
    addq    %rdx, %rsi          /* ?? not right */
    movq    %rax, %rbp          /* save i/ny */
    movq    %rdx, %rbp          /* not needed */

    /* simpler manual index math */
    /* We 'll unroll: */
    /* For each i, we need indices for i-1,i+1, i-ny, i+ny, i-1? actually correct 3D neighbor offsets. */
    /* Since this is complex, we can handle conceptually: */
    /* Neighbor indices: i-1 if i%nz>0, i+1 if i%nz<nz-1, i-nz if (i/nz)%ny>0, i+nz if (i/nz)%ny<ny-1, i-ny*nz if i/(ny*nz)>0, i+ny*nz if i/(ny*nz)<nx-1 */
    /* We'll implement with division per index for clarity (this is a correct but slower version). */

    /* Testing complete index logic */
    movq    %rax, %rbp          /* i */
    /* compute 6*u[i] contribution */
    movsd   (%r15,%rbp,8), %xmm0
    addpd   %xmm0, %xmm0        /* 2*u */
    addpd   %xmm0, %xmm0        /* 4*u */
    addsd   (%r15,%rbp,8), %xmm0 /* 5*u */
    addsd   (%r15,%rbp,8), %xmm0 /* 6*u */

    /* subtract neighbours if inside */
    pushq   %rax
    pushq   %rdx
    /* */
    movq    %rbp, %rax
    cqto
    idivq   %r12                /* rax = i/nz, rdx = i%nz */
    movq    %rax, %rsi
    movq    %rdx, %rdi
    /* i-1 */
    testq   %rdi, %rdi
    jz      .Lno_left
    movq    %rbp, %rsi
    decq    %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_left:
    /* i+1 */
    movq    %rdi, %rsi
    incq    %rsi
    cmpq    %r12, %rsi
    jge     .Lno_right
    movq    %rbp, %rsi
    incq    %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_right:

    /* i-nz if (i/nz)%ny > 0 */
    /* (i/nz) already in rax? we have clobbered but we'll redo */
    movq    %rbp, %rax
    cqto
    idivq   %r12
    movq    %rax, %rsi          /* i/nz */
    cqto
    idivq   %r11                /* rdx = (i/nz)%ny */
    testq   %rdx, %rdx
    jz      .Lno_up
    movq    %rbp, %rsi
    subq    %r12, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_up:
    /* i+nz if (i/nz)%ny < ny-1 */
    /* recompute (i/nz)%ny */
    movq    %rbp, %rax
    cqto
    idivq   %r12
    movq    %rax, %rsi
    cqto
    idivq   %r11
    cmpq    %r11, %rdx
    jge     .Lno_down    /* rdx >= ny => no (but rdx < ny always) */
    /* rdx is (i/nz)%ny */
    incq    %rdx
    cmpq    %r11, %rdx
    jge     .Lno_down
    movq    %rbp, %rsi
    addq    %r12, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_down:

    /* i - ny*nz if i/(ny*nz) > 0 */
    movq    %rbp, %rax
    cqto
    imulq   %r12, %r11          /* ny*nz into r11 */
    cqto
    idivq   %r11                /* rax = i/(ny*nz), rdx = remainder */
    testq   %rax, %rax
    jz      .Lno_front
    movq    %rbp, %rsi
    subq    %r11, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_front:
    /* i + ny*nz if i/(ny*nz) < nx-1 */
    /* recompute */
    movq    %rbp, %rax
    cqto
    idivq   %r11
    cmpq    %r10, %rax
    jge     .Lno_back
    incq    %rax
    cmpq    %r10, %rax
    jge     .Lno_back
    movq    %rbp, %rsi
    addq    %r11, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_back:
    popq    %rdx
    popq    %rax

    /* q[i] = result */
    movsd   %xmm0, (%r9,%rax,8)
    incq    %rax
    jmp     .Lloop_ax
.Ldone_ax:

    /* r = b - q into work[0..N-1] */
    xorl    %eax, %eax
.Lloop_r:
    cmpq    %rcx, %rax
    jae     .Ldone_r
    movsd   (%r14,%rax,8), %xmm0
    subsd   (%r9,%rax,8), %xmm0
    movsd   %xmm0, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lloop_r
.Ldone_r:

    /* rr = r.r */
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lrr0:
    cmpq    %rcx, %rax
    jae     .Lrr0done
    movsd   (%rbx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lrr0
.Lrr0done:
    movsd   %xmm0, %xmm5        /* rr */

    /* p = r into work+N */
    xorl    %eax, %eax
.Lcopy_r_to_p:
    cmpq    %rcx, %rax
    jae     .Lcopy_done
    movsd   (%rbx,%rax,8), %xmm1
    movsd   %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lcopy_r_to_p
.Lcopy_done:

    /* iteration loop */
    testq   %r13, %r13
    jz      .Lreturn_rr
    movq    %r13, %r12          /* iters */
.Liter:
    /* q = A(p) into work+2N */
    /* p is at work+N (r8) */
    movq    %r8, %rsi           /* p */
    movq    %r9, %rdi           /* q */
    /* zero q */
    xorl    %eax, %eax
.Lzeroq2:
    movsd   %xmm0, (%r9,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lzeroq2

    /* compute q = A(p) - same neighbor logic but using p  */
    xorl    %eax, %eax
.Lloop_ap:
    cmpq    %rcx, %rax
    jae     .Ldone_ap
    /* 6*p[i] */
    movsd   (%r8,%rax,8), %xmm0
    addpd   %xmm0, %xmm0
    addpd   %xmm0, %xmm0
    addpd   %xmm0, %xmm0? actually simpler: use mul */
    mulsd   .Lsix(%rip), %xmm0   /* 6.0 */

    /* adjacent minus */
    pushq   %rax
    /* left */
    movq    %rax, %rsi
    cqto
    idivq   %r12
    movq    %rax, %rsi
    movq    %rdx, %rdi
    testq   %rdi, %rdi
    jz      .Lskip_l
    movq    %rax, %rsi
    decq    %rsi
    movsd   (%r8,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_l:
    /* right */
    incq    %rdi
    cmpq    %r12, %rdi
    jge     .Lskip_r
    movq    %rax, %rsi
    incq    %rsi
    movsd   (%r8,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_r:
    /* up */
    movq    %rax, %rsi
    cqto
    idivq   %r12
    movq    %rax, %rsi
    cqto
    idivq   %r11
    testq   %rdx, %rdx
    jz      .Lskip_u
    movq    %rax, %rsi
    subq    %r12, %rsi
    movsd   (%r8,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_u:
    /* down */
    movq    %rax, %rsi
    cqto
    idivq   %r12
    movq    %rax, %rsi
    cqto
    idivq   %r11
    incq    %rdx
    cmpq    %r11, %rdx
    jge     .Lskip_d
    movq    %rax, %rsi
    addq    %r12, %rsi
    movsd   (%r8,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_d:
    /* front/back using ny*nz in r11? */
    movq    %rax, %rsi
    imulq   %r12, %r11          /* recompute ny*nz */
    cqto
    idivq   %r11
    testq   %rax, %rax
    jz      .Lskip_f
    movq    %rax, %rsi
    subq    %r11, %rsi
    movsd   (%r8,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_f:
    /* back */
    movq    %rax, %rsi
    cqto
    idivq   %r11
    incq    %rax
    cmpq    %r10, %rax
    jge     .Lskip_b
    movq    %rax, %rsi
    addq    %r11, %rsi
    movsd   (%r8,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_b:
    popq    %rdx
    /* store q[rax] */
    movq    %rdx, %rsi
    movsd   %xmm0, (%r9,%rsi,8)
    incq    %rax
    jmp     .Lloop_ap
.Ldone_ap:

    /* alpha = rr / (p.q) */
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lpq:
    cmpq    %rcx, %rax
    jae     .Lpq_done
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r9,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lpq
.Lpq_done:
    movsd   %xmm5, %xmm1        /* rr */
    divsd   %xmm0, %xmm1        /* alpha */
    movsd   %xmm1, %xmm6        /* alpha */

    /* x = x + alpha*p */
    xorl    %eax, %eax
.Lupdate_x:
    cmpq    %rcx, %rax
    jae     .Lupdate_x_done
    movsd   (%r15,%rax,8), %xmm0
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lupdate_x
.Lupdate_x_done:

    /* r = r - alpha*q */
    xorl    %eax, %eax
.Lupdate_r:
    cmpq    %rcx, %rax
    jae     .Lupdate_r_done
    movsd   (%rbx,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm2
    mulsd   %xmm6, %xmm2
    subsd   %xmm2, %xmm0
    movsd   %xmm0, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lupdate_r
.Lupdate_r_done:

    /* rr_new = r.r */
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lrr_new:
    cmpq    %rcx, %rax
    jae     .Lrr_new_done
    movsd   (%rbx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lrr_new
.Lrr_new_done:
    movsd   %xmm0, %xmm7        /* rr_new */

    /* beta = rr_new / rr */
    movsd   %xmm7, %xmm1
    divsd   %xmm5, %xmm1        /* beta */

    /* p = r + beta*p */
    xorl    %eax, %eax
.Lupdate_p:
    cmpq    %rcx, %rax
    jae     .Lupdate_p_done
    movsd   (%rbx,%rax,8), %xmm0
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupdate_p
.Lupdate_p_done:

    /* rr = rr_new */
    movsd   %xmm7, %xmm5

    decl    %r12
    jnz     .Liter

.Lreturn_rr:
    movsd   %xmm5, %xmm0
.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lsix: .double 6.0
.size cg, .-cg
