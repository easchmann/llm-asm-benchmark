    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = n, r13 = m
    movq    %rdi, %r12
    movq    %rsi, %r13

    # r14 = C, r15 = A
    movq    %rdx, %r14
    movq    %rcx, %r15

    # We will keep beta in xmm2, alpha in xmm3
    movsd   %xmm1, %xmm2
    movsd   %xmm0, %xmm3

    # Loop over i (rows of C)
    xorl    %ebx, %ebx              # i = 0
.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # r8 = row offset for A[i] ( i * m )
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r8     # r8 = &A[i][0]

    # Loop over j (0..i)
    xorl    %r9d, %r9d              # j = 0
.Lj_loop:
    cmpq    %rbx, %r9
    jg      .Lnext_i

    # Compute address of C[i][j]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    leaq    (%r14,%rax,8), %r10     # r10 = &C[i][j]

    # Compute address of A[j][0]
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r11     # r11 = &A[j][0]

    # Load C[i][j]
    movsd   (%r10), %xmm4

    # xmm4 = beta * C[i][j]
    mulsd   %xmm2, %xmm4

    # We'll do dot product sum in xmm5 -> initialize to 0
    xorpd   %xmm5, %xmm5

    # k = 0..m-1
    xorl    %r13d, %r13d            # k = 0
.Lk_loop:
    cmpq    %r13, %r13              # comparing r13 (m) with itself to easily mismatch? Actually we'll use r13 as k register
    # Better: use r13 as scratch, but we need both m and k. So:
    # We'll save m inside r11 and use rcx for k
    # Actually just rebind: keep m in r13, but use rcx for k

    # Reset loop counters:
    # Let's swap meaning: use r13 = m, use rcx = k
    # (We'll set rcx = 0 here)
    xorl    %ecx, %ecx
.Lk_inner:
    cmpq    %r13, %rcx
    jge     .Lend_k

    # Load A[i][k] and A[j][k]
    movsd   (%r8,%rcx,8), %xmm6    # A[i][k]
    movsd   (%r11,%rcx,8), %xmm7    # A[j][k]
    mulsd   %xmm7, %xmm6            # A[i][k] * A[j][k]
    addsd   %xmm6, %xmm5            # sum += ...

    incq    %rcx
    jmp     .Lk_inner
.Lend_k:

    # alpha * sum
    mulsd   %xmm3, %xmm5

    # C[i][j] = beta*oldC + alpha*sum
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r10)

    incq    %r9
    jmp     .Lj_loop

.Lnext_i:
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
