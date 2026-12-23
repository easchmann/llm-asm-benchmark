/* cg: Conjugate gradient solver for 3D Laplacian-like operator */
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
    movq    %rax, %rdx          /* Save N for later */
    
    /* Compute q = A(x) into work+2N */
    leaq    (%rbx,%rcx,8), %r9  /* work + N -> p */
    leaq    (%rbx,%rcx,8), %r8  /* work + 2N pointer */
    addq    %rcx, %r8
    shlq    $3, %r8
    addq    %rbx, %r8           /* r8 = work + 2N */
    
    /* Zero q */
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lzeroq:
    cmpq    %rcx, %rax
    jae     .Lzeroq_done
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzeroq
.Lzeroq_done:

    /* Compute q = A(x) into r8 */
    xorl    %eax, %eax          /* i = 0 */
    movq    %r12, %rsi          /* nz */
    movq    %r11, %rdi          /* ny */
    imulq   %r12, %rdi          /* ny*nz */

.Lloop_ax:
    cmpq    %rcx, %rax
    jae     .Ldone_ax

    /* load x[i] */
    movsd   (%r15,%rax,8), %xmm0
    mulsd   .Lsix(%rip), %xmm0  /* 6*u */

    /* left neighbour: i-1 if i%nz>0 */
    movq    %rax, %rbp
    cqto
    idivq   %rsi                /* rax = i/nz, rdx = i%nz */
    testq   %rdx, %rdx
    jz      .Lno_left
    movq    %rbp, %rsi
    decq    %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_left:

    /* right neighbour: i+1 if i%nz < nz-1 */
    movq    %rax, %rsi          /* i/nz */
    movq    %rdx, %rdi          /* i%nz */
    leaq    1(%rdi), %rdi
    cmpq    %r12, %rdi
    jge     .Lno_right
    movq    %rbp, %rsi
    incq    %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_right:

    /* up neighbour: i-nz if (i/nz)%ny > 0 */
    movq    %rbp, %rax
    cqto
    idivq   %r12                /* rax = i/nz, rdx = i%nz */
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

    /* down neighbour: i+nz if (i/nz)%ny < ny-1 */
    movq    %rbp, %rax
    cqto
    idivq   %r12
    movq    %rax, %rsi
    cqto
    idivq   %r11
    leaq    1(%rdx), %rdi
    cmpq    %r11, %rdi
    jge     .Lno_down
    movq    %rbp, %rsi
    addq    %r12, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_down:

    /* front neighbour: i-ny*nz if i/(ny*nz) > 0 */
    movq    %rbp, %rax
    cqto
    idivq   %rdi                /* rdi = ny*nz */
    testq   %rax, %rax
    jz      .Lno_front
    movq    %rbp, %rsi
    subq    %rdi, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_front:

    /* back neighbour: i+ny*nz if i/(ny*nz) < nx-1 */
    movq    %rbp, %rax
    cqto
    idivq   %rdi
    leaq    1(%rax), %rsi
    cmpq    %r10, %rsi
    jge     .Lno_back
    movq    %rbp, %rsi
    addq    %rdi, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_back:

    /* store q[i] */
    movsd   %xmm0, (%r8,%rbp,8)
    movq    %rbp, %rax
    incq    %rax
    jmp     .Lloop_ax
.Ldone_ax:

    /* r = b - q into work[0..N-1] */
    xorl    %eax, %eax
.Lloop_r:
    cmpq    %rcx, %rax
    jae     .Ldone_r
    movsd   (%r14,%rax,8), %xmm0
    subsd   (%r8,%rax,8), %xmm0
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

    /* p = r into work+N (r9) */
    xorl    %eax, %eax
.Lcopy_r_to_p:
    cmpq    %rcx, %rax
    jae     .Lcopy_done
    movsd   (%rbx,%rax,8), %xmm1
    movsd   %xmm1, (%r9,%rax,8)
    incq    %rax
    jmp     .Lcopy_r_to_p
.Lcopy_done:

    /* iteration loop */
    testq   %r13, %r13
    jz      .Lreturn_rr
    movq    %r13, %r12          /* iters */

.Liter:
    /* q = A(p) into r8 */
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Lzeroq2:
    cmpq    %rcx, %rax
    jae     .Lzeroq2_done
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzeroq2
.Lzeroq2_done:

    xorl    %eax, %eax          /* i = 0 */
    movq    %r12, %rsi          /* nz */
    movq    %r11, %rdi          /* ny */
    imulq   %r12, %rdi          /* ny*nz */

.Lloop_ap:
    cmpq    %rcx, %rax
    jae     .Ldone_ap

    movsd   (%r9,%rax,8), %xmm0
    mulsd   .Lsix(%rip), %xmm0  /* 6*p[i] */

    /* left */
    movq    %rax, %rbp
    cqto
    idivq   %rsi
    testq   %rdx, %rdx
    jz      .Lskip_l
    movq    %rbp, %rsi
    decq    %rsi
    movsd   (%r9,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_l:

    /* right */
    movq    %rdx, %rdi
    leaq    1(%rdi), %rdi
    cmpq    %r12, %rdi
    jge     .Lskip_r
    movq    %rbp, %rsi
    incq    %rsi
    movsd   (%r9,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_r:

    /* up */
    movq    %rbp, %rax
    cqto
    idivq   %r12
    movq    %rax, %rsi
    cqto
    idivq   %r11
    testq   %rdx, %rdx
    jz      .Lskip_u
    movq    %rbp, %rsi
    subq    %r12, %rsi
    movsd   (%r9,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_u:

    /* down */
    movq    %rbp, %rax
    cqto
    idivq   %r12
    movq    %rax, %rsi
    cqto
    idivq   %r11
    leaq    1(%rdx), %rdi
    cmpq    %r11, %rdi
    jge     .Lskip_d
    movq    %rbp, %rsi
    addq    %r12, %rsi
    movsd   (%r9,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_d:

    /* front */
    movq    %rbp, %rax
    cqto
    idivq   %rdi                /* rdi = ny*nz */
    testq   %rax, %rax
    jz      .Lskip_f
    movq    %rbp, %rsi
    subq    %rdi, %rsi
    movsd   (%r9,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_f:

    /* back */
    movq    %rbp, %rax
    cqto
    idivq   %rdi
    leaq    1(%rax), %rsi
    cmpq    %r10, %rsi
    jge     .Lskip_b
    movq    %rbp, %rsi
    addq    %rdi, %rsi
    movsd   (%r9,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_b:

    movsd   %xmm0, (%r8,%rbp,8)
    movq    %rbp, %rax
    incq    %rax
    jmp     .Lloop_ap
.Ldone_ap:

    /* alpha = rr / (p.q) */
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lpq:
    cmpq    %rcx, %rax
    jae     .Lpq_done
    movsd   (%r9,%rax,8), %xmm1
    mulsd   (%r8,%rax,8), %xmm1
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
    movsd   (%r9,%rax,8), %xmm2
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
    movsd   (%r8,%rax,8), %xmm2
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
    movsd   (%r9,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r9,%rax,8)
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
