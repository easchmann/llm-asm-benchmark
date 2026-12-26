    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   A: n x m row-major, element (i,j) = A[i*m + j]
#   s, p: length m
#   q, r: length n
#   s = A^T * r   (s_i = sum_j A[j*m + i] * r[j])
#   q = A * p     (q_i = sum_j A[i*m + j] * p[j])

bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q,
    # r9 = p, 8(%rbp) = r
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8, %rbx         # rbx = q
    movq    %r9, %r10         # r10 = p
    movq    16(%rbp), %r11    # r11 = r

    # ---- Compute s = A^T * r (size m) ----
    xorl    %eax, %eax        # i = 0
.Ls_loop:
    cmpq    %r12, %rax
    jge     .Lq_start

    xorpd   %xmm0, %xmm0      # sum = 0.0
    xorl    %ecx, %ecx        # j = 0
    # We will iterate over columns for each i:
    # element (j,i) is at A[j*m + i] (since row-major)
    movq    %r14, %rdx        # ptr = A + i
.Ls_inner:
    cmpq    %r13, %rcx
    jge     .Ls_out

    movsd   (%rdx), %xmm1     # load A[j*m + i]
    mulsd   (%r11,%rcx,8), %xmm1  # * r[j]
    addsd   %xmm1, %xmm0
    addq    %r12, %rdx        # move to next row (advance by m)
    incq    %rcx
    jmp     .Ls_inner

.Ls_out:
    movsd   %xmm0, (%r15,%rax,8)   # s[i] = sum
    incq    %rax
    jmp     .Ls_loop

.Lq_start:
    # ---- Compute q = A * p (size n) ----
    xorl    %eax, %eax        # i = 0
.Lq_loop:
    cmpq    %r13, %rax
    jge     .Ldone

    xorpd   %xmm0, %xmm0      # sum = 0.0
    # pointer to row i: A + i*m
    movq    %r14, %rdx
    imulq   %r12, %rax, %rcx  # rcx = i*m
    addq    %rcx, %rdx        # rdx = A + i*m

    xorl    %ecx, %ecx        # j = 0
.Lq_inner:
    cmpq    %r12, %rcx
    jge     .Lq_out

    movsd   (%rdx), %xmm1     # A[i*m + j]
    mulsd   (%r10,%rcx,8), %xmm1  # * p[j]
    addsd   %xmm1, %xmm0
    incq    %rcx
    addq    $8, %rdx          # advance to next column
    jmp     .Lq_inner

.Lq_out:
    movsd   %xmm0, (%rbx,%rax,8)   # q[i] = sum
    incq    %rax
    jmp     .Lq_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
