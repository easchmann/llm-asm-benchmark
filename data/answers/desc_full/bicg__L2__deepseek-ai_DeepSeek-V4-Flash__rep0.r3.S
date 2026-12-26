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
    xorpd %xmm0, %xmm0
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
    xorq  %rcx, %rcx          # j = 0 (column of A, index into s)
.Ls_outer:
    cmpq  %r10, %rcx
    jge   .Ls_done

    xorpd %xmm5, %xmm5        # sum = 0
    xorq  %rax, %rax          # i = 0 (row of A)

.Ls_loop:
    cmpq  %r11, %rax
    jge   .Ls_store

    # A[i*m + j] = A[i*m + j]
    movq  %rax, %r9
    imulq %r10, %r9
    addq  %rcx, %r9
    
    movsd (%rbx,%r9,8), %xmm0
    mulsd (%r15,%rax,8), %xmm0
    addsd %xmm0, %xmm5

    incq  %rax
    jmp   .Ls_loop

.Ls_store:
    movsd  %xmm5, (%r12,%rcx,8)

    incq  %rcx
    jmp   .Ls_outer
.Ls_done:

    # ---------- q = A * p ----------
    xorq  %rcx, %rcx          # i = 0 (row of A, index into q)
.Lq_outer:
    cmpq  %r11, %rcx
    jge   .Lq_done

    xorpd %xmm5, %xmm5        # sum = 0
    xorq  %rax, %rax          # j = 0 (column of A)

.Lq_loop:
    cmpq  %r10, %rax
    jge   .Lq_store

    # A[i*m + j] = A[rcx*m + rax]
    movq  %rcx, %r9
    imulq %r10, %r9
    addq  %rax, %r9
    
    movsd (%rbx,%r9,8), %xmm0
    mulsd (%r14,%rax,8), %xmm0
    addsd %xmm0, %xmm5

    incq  %rax
    jmp   .Lq_loop

.Lq_store:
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
