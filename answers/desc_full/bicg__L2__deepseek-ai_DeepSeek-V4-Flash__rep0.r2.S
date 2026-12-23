.globl bicg
.text

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 16(%rbp)=r

bicg:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    movq  %rdi, %r10        # m
    movq  %rsi, %r11        # n
    movq  %rdx, %rbx        # A
    movq  %rcx, %r12        # s
    movq  %r8,  %r13        # q
    movq  %r9,  %r14        # p
    movq  16(%rbp), %r15    # r

    # zero s
    xorl  %eax, %eax
.Lzero_s:
    cmpq  %r10, %rax
    jge   .Lzero_s_done
    movsd %xmm0, (%r12,%rax,8)
    incq  %rax
    jmp   .Lzero_s
.Lzero_s_done:

    # zero q
    xorl  %eax, %eax
.Lzero_q:
    cmpq  %r11, %rax
    jge   .Lzero_q_done
    movsd %xmm0, (%r13,%rax,8)
    incq  %rax
    jmp   .Lzero_q
.Lzero_q_done:

    # ---------- s = A^T * r ----------
    xorq  %rcx, %rcx          # j = 0
.Ls_outer:
    cmpq  %r10, %rcx
    jge   .Ls_done

    xorpd %xmm5, %xmm5        # sum = 0
    xorq  %rax, %rax          # i = 0

    # vectorized 4 at a time
    movq  %r11, %rdx
    andq  $-4, %rdx
    testq %rdx, %rdx
    jz    .Ls_scalar_prep

.Ls_vec_loop:
    movupd (%r15,%rax,8), %xmm0
    movupd 16(%r15,%rax,8), %xmm1

    movq  %rax, %r9
    imulq %r10, %r9
    addq  %rcx, %r9
    movupd (%rbx,%r9,8), %xmm2
    movupd 16(%rbx,%r9,8), %xmm3

    mulpd %xmm0, %xmm2
    mulpd %xmm1, %xmm3
    addpd %xmm2, %xmm5
    addpd %xmm3, %xmm5

    addq  $4, %rax
    cmpq  %rdx, %rax
    jl    .Ls_vec_loop

.Ls_scalar_prep:
    movq  %r11, %rdx
    andq  $3, %rdx
    testq %rdx, %rdx
    jz    .Ls_store

.Ls_scalar_loop:
    movq  %rax, %r9
    imulq %r10, %r9
    addq  %rcx, %r9
    movsd (%rbx,%r9,8), %xmm0
    mulsd (%r15,%rax,8), %xmm0
    addsd %xmm0, %xmm5
    incq  %rax
    decq  %rdx
    jnz   .Ls_scalar_loop

.Ls_store:
    movapd %xmm5, %xmm6
    unpckhpd %xmm5, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, (%r12,%rcx,8)

    incq  %rcx
    jmp   .Ls_outer
.Ls_done:

    # ---------- q = A * p ----------
    xorq  %rcx, %rcx          # i = 0
.Lq_outer:
    cmpq  %r11, %rcx
    jge   .Lq_done

    xorpd %xmm5, %xmm5        # sum = 0
    xorq  %rax, %rax          # j = 0

    movq  %r10, %rdx
    andq  $-4, %rdx
    testq %rdx, %rdx
    jz    .Lq_scalar_prep

.Lq_vec_loop:
    movupd (%r14,%rax,8), %xmm0
    movupd 16(%r14,%rax,8), %xmm1

    movq  %rcx, %r9
    imulq %r10, %r9
    addq  %rax, %r9
    movupd (%rbx,%r9,8), %xmm2
    movupd 16(%rbx,%r9,8), %xmm3

    mulpd %xmm0, %xmm2
    mulpd %xmm1, %xmm3
    addpd %xmm2, %xmm5
    addpd %xmm3, %xmm5

    addq  $4, %rax
    cmpq  %rdx, %rax
    jl    .Lq_vec_loop

.Lq_scalar_prep:
    movq  %r10, %rdx
    andq  $3, %rdx
    testq %rdx, %rdx
    jz    .Lq_store

.Lq_scalar_loop:
    movq  %rcx, %r9
    imulq %r10, %r9
    addq  %rax, %r9
    movsd (%rbx,%r9,8), %xmm0
    mulsd (%r14,%rax,8), %xmm0
    addsd %xmm0, %xmm5
    incq  %rax
    decq  %rdx
    jnz   .Lq_scalar_loop

.Lq_store:
    movapd %xmm5, %xmm6
    unpckhpd %xmm5, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, (%r13,%rcx,8)

    incq  %rcx
    jmp   .Lq_outer
.Lq_done:

    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
