    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r (16(%rbp))

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    subq $8, %rsp          # align to 16

    # Save args in callee-saved registers
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # s
    movq %r8, %rbx         # q
    movq %r9, %rcx         # p
    movq 16(%rbp), %r9     # r

    # Set s[0..m-1] = 0.0
    vxorps %xmm0, %xmm0, %xmm0
    movq %r12, %rax
    testq %rax, %rax
    jle .Lzero_done
.Lzero_loop:
    movsd %xmm0, (%r15,%rax,8)   # s[rax-1] = 0
    decq %rax
    jnz .Lzero_loop
.Lzero_done:

    # Outer loop over rows i = 0 .. n-1
    xorl %r10d, %r10d        # i = 0
.Lrow_loop:
    cmpq %r13, %r10
    jge .Ldone

    # Compute row offset: i*m
    movq %r12, %rax
    imulq %r10, %rax        # i*m
    leaq (%r14,%rax,8), %rdx  # &A[i*m]

    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    vxorps %xmm1, %xmm1, %xmm1   # scalar accumulator
    xorl %r11d, %r11d        # j = 0
    
.Lscalar_sum_loop:
    cmpq %r12, %r11
    jge .Lstore_q
    movsd (%rdx,%r11,8), %xmm0
    mulsd (%rcx,%r11,8), %xmm0
    addsd %xmm0, %xmm1
    incq %r11
    jmp .Lscalar_sum_loop

.Lstore_q:
    movsd %xmm1, (%rbx,%r10,8)   # q[i] = sum

    # Now for each j in 0..m-1: s[j] += r[i] * A[i*m + j]
    movsd (%r9,%r10,8), %xmm2   # r[i]
    xorl %r11d, %r11d
.Ls_update_loop:
    cmpq %r12, %r11
    jge .Lnext_row
    movsd (%rdx,%r11,8), %xmm0
    mulsd %xmm2, %xmm0
    addsd (%r15,%r11,8), %xmm0
    movsd %xmm0, (%r15,%r11,8)
    incq %r11
    jmp .Ls_update_loop

.Lnext_row:
    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
