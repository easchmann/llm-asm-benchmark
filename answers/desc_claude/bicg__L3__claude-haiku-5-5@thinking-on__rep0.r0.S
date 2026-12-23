    .text
    .globl bicg
    .type  bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Arguments (System V AMD64):
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# For each row i in [0, n):
#   q[i] = sum_j A[i][j] * p[j]
#   s[j] += A[i][j] * r[i]   for all j in [0, m)
# s is zeroed first. A is read once.

bicg:
    # Load r pointer (7th argument) before any pushes change the stack.
    movq    8(%rsp), %r10

    # Zero s[0..m-1].
    xorq    %rax, %rax
    xorpd   %xmm0, %xmm0
.Lzero_s:
    cmpq    %rdi, %rax
    jge     .Lzero_s_done
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_s
.Lzero_s_done:

    # Save callee-saved registers used below.
    pushq   %r12
    pushq   %r13

    xorq    %r11, %r11              # i = 0
    movq    %rdx, %r12              # r12 = pointer to row i of A
    movq    %rdi, %r13
    andq    $-2, %r13               # r13 = m rounded down to even

.Lrow_loop:
    cmpq    %rsi, %r11
    jge     .Ldone

    # xmm1 = {r[i], r[i]}
    movsd   (%r10,%r11,8), %xmm1
    unpcklpd %xmm1, %xmm1

    xorpd   %xmm2, %xmm2            # xmm2 = partial sums for q[i]
    xorq    %rax, %rax              # j = 0

    # Vectorized body: two columns per iteration.
.Lvec_loop:
    cmpq    %r13, %rax
    jge     .Lvec_done

    movupd  (%r12,%rax,8), %xmm3    # a = A[i][j..j+1]
    movupd  (%r9,%rax,8), %xmm4     # p[j..j+1]

    movapd  %xmm3, %xmm5
    mulpd   %xmm4, %xmm5            # a * p
    addpd   %xmm5, %xmm2            # accumulate q[i]

    movapd  %xmm3, %xmm6
    mulpd   %xmm1, %xmm6            # a * r[i]
    movupd  (%rcx,%rax,8), %xmm7    # s[j..j+1]
    addpd   %xmm6, %xmm7
    movupd  %xmm7, (%rcx,%rax,8)

    addq    $2, %rax
    jmp     .Lvec_loop

.Lvec_done:
    # Horizontal add of xmm2: low lane += high lane.
    movapd  %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm2

    # Scalar tail when m is odd.
    cmpq    %rdi, %rax
    jge     .Lrow_store
    movsd   (%r12,%rax,8), %xmm3    # a = A[i][j]
    movsd   (%r9,%rax,8), %xmm4     # p[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2            # q[i] partial
    mulsd   %xmm1, %xmm3            # a * r[i]
    addsd   (%rcx,%rax,8), %xmm3
    movsd   %xmm3, (%rcx,%rax,8)

.Lrow_store:
    movsd   %xmm2, (%r8,%r11,8)    # q[i] = dot product

    # Advance to next row.
    leaq    (%r12,%rdi,8), %r12
    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
