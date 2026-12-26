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
    subq    $88, %rsp

    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 16(%rbp)=work
    movq    %rdi, -72(%rbp)      # nx
    movq    %rsi, -64(%rbp)      # ny
    movq    %rdx, -56(%rbp)      # nz
    movq    %rcx, -48(%rbp)      # iters
    movq    %r8, -40(%rbp)       # b
    movq    %r9, -32(%rbp)       # x
    movq    16(%rbp), %rax
    movq    %rax, -24(%rbp)      # work

    # n = nx * ny * nz
    movq    -72(%rbp), %rax
    imulq   -64(%rbp), %rax
    imulq   -56(%rbp), %rax
    movq    %rax, -80(%rbp)      # n

    # r = work, p = work + n, q = work + 2n
    movq    -24(%rbp), %rax
    movq    %rax, -16(%rbp)      # r
    movq    %rax, %rbx
    movq    -80(%rbp), %rdx
    leaq    (%rax,%rdx,8), %rcx
    movq    %rcx, -8(%rbp)       # p
    leaq    (%rax,%rdx,16), %rcx
    movq    %rcx, 0(%rbp)        # q

    # apply(x -> q)
    movq    -72(%rbp), %rdi
    movq    -64(%rbp), %rsi
    movq    -56(%rbp), %rdx
    movq    -32(%rbp), %rcx
    movq    0(%rbp), %r8
    call    apply

    # r[i] = b[i] - q[i]; p[i] = r[i]  for i=0..n-1
    movq    -80(%rbp), %rcx
    xorl    %eax, %eax
.Linit:
    cmpq    %rcx, %rax
    jge     .Ldone_init
    movq    -40(%rbp), %rdx
    movsd   (%rdx,%rax,8), %xmm0
    movq    0(%rbp), %rdx
    subsd   (%rdx,%rax,8), %xmm0
    movq    -16(%rbp), %rdx
    movsd   %xmm0, (%rdx,%rax,8)
    movq    -8(%rbp), %rdx
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .Linit
.Ldone_init:

    # rr = dot(n, r, r)
    movq    -80(%rbp), %rdi
    movq    -16(%rbp), %rsi
    movq    -16(%rbp), %rdx
    call    dot
    movsd   %xmm0, -88(%rbp)     # rr

    # loop over iters
    movq    -48(%rbp), %rcx
    testq   %rcx, %rcx
    jle     .Lend

.Lloop:
    # apply(p -> q)
    movq    -72(%rbp), %rdi
    movq    -64(%rbp), %rsi
    movq    -56(%rbp), %rdx
    movq    -8(%rbp), %rcx
    movq    0(%rbp), %r8
    call    apply

    # alpha = rr / dot(p, q)
    movq    -80(%rbp), %rdi
    movq    -8(%rbp), %rsi
    movq    0(%rbp), %rdx
    call    dot
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -96(%rbp)     # alpha

    # update x and r
    movq    -80(%rbp), %rcx
    xorl    %eax, %eax
.Lupdate:
    cmpq    %rcx, %rax
    jge     .Ldone_update
    movsd   -96(%rbp), %xmm0
    movq    -8(%rbp), %rdx
    mulsd   (%rdx,%rax,8), %xmm0
    movq    -32(%rbp), %rdx
    addsd   (%rdx,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)

    movsd   -96(%rbp), %xmm0
    movq    0(%rbp), %rdx
    mulsd   (%rdx,%rax,8), %xmm0
    movq    -16(%rbp), %rdx
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lupdate
.Ldone_update:

    # rr_new = dot(r, r)
    movq    -80(%rbp), %rdi
    movq    -16(%rbp), %rsi
    movq    -16(%rbp), %rdx
    call    dot
    movsd   %xmm0, -104(%rbp)    # rr_new

    # beta = rr_new / rr
    movsd   -104(%rbp), %xmm0
    divsd   -88(%rbp), %xmm0
    movsd   %xmm0, -112(%rbp)    # beta

    # update p
    movq    -80(%rbp), %rcx
    xorl    %eax, %eax
.Lupdatep:
    cmpq    %rcx, %rax
    jge     .Ldone_updatep
    movsd   -112(%rbp), %xmm0
    movq    -8(%rbp), %rdx
    mulsd   (%rdx,%rax,8), %xmm0
    movq    -16(%rbp), %rdx
    addsd   (%rdx,%rax,8), %xmm0
    movq    -8(%rbp), %rdx
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lupdatep
.Ldone_updatep:

    # rr = rr_new
    movsd   -104(%rbp), %xmm0
    movsd   %xmm0, -88(%rbp)

    decq    -48(%rbp)
    jnz     .Lloop

.Lend:
    movsd   -88(%rbp), %xmm0
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# apply: rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
apply:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    movq    %rdi, -24(%rbp)  # nx
    movq    %rsi, -32(%rbp)  # ny
    movq    %rdx, -40(%rbp)  # nz
    movq    %rcx, -48(%rbp)  # u
    movq    %r8, -56(%rbp)   # v

    movq    -40(%rbp), %rax
    imulq   -32(%rbp), %rax
    movq    %rax, -16(%rbp)  # ny*nz

    xorl    %r12d, %r12d     # i
.Li:
    movq    -24(%rbp), %rax
    cmpq    %rax, %r12
    jge     .Ldone_iter

    xorl    %r13d, %r13d     # j
.Lj:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r13
    jge     .Ldone_j

    xorl    %r14d, %r14d     # k
.Lk:
    movq    -40(%rbp), %rax
    cmpq    %rax, %r14
    jge     .Ldone_k

    # c = (i*ny + j)*nz + k
    movq    %r12, %rax
    imulq   -32(%rbp), %rax
    addq    %r13, %rax
    imulq   -40(%rbp), %rax
    addq    %r14, %rax
    movq    %rax, %r15        # c

    # s = 6*u[c]
    movq    -48(%rbp), %rdx
    movsd   (%rdx,%r15,8), %xmm0
    movsd   %xmm0, -8(%rbp)
    addsd   %xmm0, %xmm0
    addsd   -8(%rbp), %xmm0
    addsd   -8(%rbp), %xmm0
    addsd   -8(%rbp), %xmm0
    addsd   -8(%rbp), %xmm0   # 6*val

    # if i>0: s -= u[c - ny*nz]
    testq   %r12, %r12
    jle     .Lskip_i_pos
    movq    -16(%rbp), %rax
    imulq   $-1, %rax, %rax
    leaq    (%r15,%rax), %rcx
    movq    -48(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_i_pos:

    # if i < nx-1: s -= u[c + ny*nz]
    movq    -24(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r12
    jge     .Lskip_i_neg
    movq    -16(%rbp), %rax
    leaq    (%r15,%rax), %rcx
    movq    -48(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_i_neg:

    # if j>0: s -= u[c - nz]
    testq   %r13, %r13
    jle     .Lskip_j_pos
    movq    -40(%rbp), %rax
    imulq   $-1, %rax, %rax
    leaq    (%r15,%rax), %rcx
    movq    -48(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_j_pos:

    # if j<ny-1: s -= u[c + nz]
    movq    -32(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r13
    jge     .Lskip_j_neg
    movq    -40(%rbp), %rax
    leaq    (%r15,%rax), %rcx
    movq    -48(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_j_neg:

    # if k>0: s -= u[c-1]
    testq   %r14, %r14
    jle     .Lskip_k_pos
    leaq    -1(%r15), %rcx
    movq    -48(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_k_pos:

    # if k<nz-1: s -= u[c+1]
    movq    -40(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r14
    jge     .Lskip_k_neg
    leaq    1(%r15), %rcx
    movq    -48(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_k_neg:

    # v[c] = s
    movq    -56(%rbp), %rdx
    movsd   %xmm0, (%rdx,%r15,8)

    incq    %r14
    jmp     .Lk
.Ldone_k:
    incq    %r13
    jmp     .Lj
.Ldone_j:
    incq    %r12
    jmp     .Li
.Ldone_iter:

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# dot: rdi=n, rsi=a, rdx=b
dot:
    pushq   %rbp
    movq    %rsp, %rbp
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Ldot:
    cmpq    %rdi, %rax
    jge     .Ldone_dot
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Ldot
.Ldone_dot:
    popq    %rbp
    ret
    .size cg, .-cg
