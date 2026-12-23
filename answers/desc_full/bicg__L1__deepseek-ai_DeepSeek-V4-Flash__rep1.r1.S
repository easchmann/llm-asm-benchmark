    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r (8(%rsp))

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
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

    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    # For j in steps of 4 using AVX
    vxorps %xmm1, %xmm1, %xmm1   # accumulate sum -> use xmm1 scalar for now
    xorl %r11d, %r11d        # j = 0
    movq %r12, %rax          # m
    # If m < 4, just scalar loop
    cmpq $4, %rax
    jl .Lscalar_sum

    # vectorized: process 4 at a time in AVX
    vxorps %ymm0, %ymm0, %ymm0   # accumulator vector (4 doubles)
    movq %r14, %rdx           # base A
    movq %rcx, %rsi           # base p

.Lvec_loop:
    leaq (%r11,%r11,2), %rdi   # 3*j
    leaq (%r10,%r10,2), %r8    # 3*i (not used here)
    movq %r12, %rax
    imulq %r10, %rax          # i*m
    addq %r11, %rax           # +j
    leaq (%rdx,%rax,8), %rax  # &A[i*m + j]
    vmovupd (%rax), %ymm2     # load A[i*m + j .. j+3]
    vmovupd (%rsi,%r11,8), %ymm3 # load p[j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm0  # ymm0 += ymm2*ymm3

    addq $4, %r11
    movq %r12, %rax
    subq $3, %rax
    cmpq %r11, %rax           # if j+3 < m continue
    jg .Lvec_loop

    # reduce vector to scalar
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vpermilpd $1, %ymm0, %ymm1
    vaddsd %xmm1, %xmm0, %xmm0
    # xmm0 now contains sum of 4 doubles
    # handle remaining tail scalar (j still <= m-1)

    movq %r12, %rax
    subq %r11, %rax          # remaining = m - j
    movq %xmm0, %xmm1        # move accumulated into xmm1
    testq %rax, %rax
    jle .Lstore_q

.Lscalar_tail:
    movq %r12, %rax
    imulq %r10, %rax
    addq %r11, %rax
    leaq (%r14,%rax,8), %rdx  # &A[i*m + j]
    leaq (%rcx,%r11,8), %rsi  # &p[j]
    movsd (%rdx), %xmm0
    mulsd (%rsi), %xmm0
    addsd %xmm0, %xmm1
    incq %r11
    decq %rax
    jg .Lscalar_tail

.Lstore_q:
    movsd %xmm1, (%rbx,%r10,8)   # q[i] = sum
    jmp .Lupdate_s

.Lscalar_sum:
    vxorps %xmm1, %xmm1, %xmm1
    xorl %r11d, %r11d
.Lscalar_sum_loop:
    movq %r12, %rax
    imulq %r10, %rax
    addq %r11, %rax
    movsd (%r14,%rax,8), %xmm0
    mulsd (%rcx,%r11,8), %xmm0
    addsd %xmm0, %xmm1
    incq %r11
    cmpq %r12, %r11
    jl .Lscalar_sum_loop
    movsd %xmm1, (%rbx,%r10,8)

.Lupdate_s:
    # Now for each j in 0..m-1: s[j] += r[i] * A[i*m + j]
    movsd (%r9,%r10,8), %xmm2   # r[i]
    xorl %r11d, %r11d
.Ls_update_loop:
    movq %r12, %rax
    imulq %r10, %rax
    addq %r11, %rax
    movsd (%r14,%rax,8), %xmm0
    mulsd %xmm2, %xmm0
    addsd (%r15,%r11,8), %xmm0
    movsd %xmm0, (%r15,%r11,8)
    incq %r11
    cmpq %r12, %r11
    jl .Ls_update_loop

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
