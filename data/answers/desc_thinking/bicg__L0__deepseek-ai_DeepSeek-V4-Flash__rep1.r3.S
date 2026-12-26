    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r (at entry)

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes (already 8 after 5 pushes, so sub 8)

    # Save arguments
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # s
    movq %r8, %rbx         # q
    movq %r9, %r10         # p
    movq 48(%rbp), %r11    # r (48 = 8*5 pushes + 8 saved rbp + 8 return addr = 48)

    # Initialize s[0..m-1] = 0.0
    xorps %xmm0, %xmm0
    movq %r12, %rax
    testq %rax, %rax
    je .Linit_done

    # Vector init for 4 doubles at a time
    movq %rax, %rcx
    shrq $2, %rcx
    xorl %edx, %edx
.Linit_vec4:
    movapd %xmm0, (%r15,%rdx,8)
    movapd %xmm0, 16(%r15,%rdx,8)
    addq $4, %rdx
    decq %rcx
    jne .Linit_vec4

    # Remainder
    movq %r12, %rax
    andq $3, %rax
    testq %rax, %rax
    je .Linit_done
.Linit_scalar:
    movsd %xmm0, (%r15,%rdx,8)
    incq %rdx
    decq %rax
    jne .Linit_scalar
.Linit_done:

    # Main loop over i (rows)
    xorl %r8d, %r8d          # i = 0
.Lq_loop:
    # q[i] = 0.0
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rbx,%r8,8)

    # Compute A_row = A + i*m
    movq %r8, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9  # r9 = A_row

    # Load r[i] and broadcast to both lanes of xmm1
    movsd (%r11,%r8,8), %xmm1
    movapd %xmm1, %xmm2
    unpcklpd %xmm1, %xmm2   # now xmm2 has r[i] in both lanes

    # Inner loop over j
    xorl %ecx, %ecx          # j = 0
    xorps %xmm3, %xmm3       # q_accum = 0.0

    # Vectorized by 2 doubles
    movq %r12, %rax
    shrq $1, %rax
    testq %rax, %rax
    je .Lrow_scalar

    xorl %edx, %edx
.Lrow_vec2:
    movapd (%r9,%rdx,8), %xmm4   # A[j], A[j+1]
    movapd (%r10,%rdx,8), %xmm5   # p[j], p[j+1]

    # q_accum += A * p
    mulpd %xmm5, %xmm4
    addpd %xmm4, %xmm3

    # s[j] += r[i] * A[j]
    movapd (%r15,%rdx,8), %xmm6   # s[j], s[j+1]
    movapd (%r9,%rdx,8), %xmm7    # A[j], A[j+1]
    mulpd %xmm2, %xmm7
    addpd %xmm7, %xmm6
    movapd %xmm6, (%r15,%rdx,8)

    addq $2, %rdx
    decq %rax
    jne .Lrow_vec2

    # Handle odd element if any
    movq %r12, %rax
    andq $1, %rax
    testq %rax, %rax
    je .Lrow_done

.Lrow_scalar:
    movsd (%r9,%rdx,8), %xmm4
    movsd (%r10,%rdx,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3

    movsd (%r15,%rdx,8), %xmm6
    movsd (%r9,%rdx,8), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, (%r15,%rdx,8)

.Lrow_done:
    # Store q[i]
    movsd %xmm3, (%rbx,%r8,8)

    incq %r8
    cmpq %r13, %r8
    jne .Lq_loop

    # Restore callee-saved registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
