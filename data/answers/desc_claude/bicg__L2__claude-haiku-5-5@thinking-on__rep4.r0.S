    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 7th arg (r) on stack
#
# Register allocation (callee-saved registers are preserved):
#   rbx = m     r12 = n     r13 = A     r14 = s
#   r15 = q     rbp = p     r11 = r

bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13
    movq %rcx, %r14
    movq %r8,  %r15
    movq %r9,  %rbp
    movq 56(%rsp), %r11          # 7th argument r (6 pushes = 48 bytes + 8 ret addr)

    # ------------------------------------------------------------
    # Step 1: s[0..m-1] = 0
    # ------------------------------------------------------------
    xorpd %xmm0, %xmm0
    xorl  %eax, %eax
.Lzero_loop:
    cmpq  %rbx, %rax
    jge   .Lzero_done
    movsd %xmm0, (%r14,%rax,8)
    incq  %rax
    jmp   .Lzero_loop
.Lzero_done:

    # ------------------------------------------------------------
    # Step 2: s += r[i] * A[i, :]  for each row i  (s = A^T r)
    # ------------------------------------------------------------
    xorl  %ecx, %ecx             # i = 0
    movq  %r13, %rdx             # rowA = A
.Ls_row:
    cmpq  %r12, %rcx
    jge   .Ls_done

    movsd (%r11,%rcx,8), %xmm1   # xmm1 = r[i]
    unpcklpd %xmm1, %xmm1        # xmm1 = {r[i], r[i]}

    xorl  %eax, %eax             # j = 0
    movq  %rbx, %r8
    subq  $1, %r8                # r8 = m - 1
.Ls_vec:
    cmpq  %r8, %rax              # need j + 1 < m
    jge   .Ls_tail
    movupd (%rdx,%rax,8), %xmm2  # A[i, j..j+1]
    mulpd %xmm1, %xmm2
    movupd (%r14,%rax,8), %xmm3  # s[j..j+1]
    addpd %xmm2, %xmm3
    movupd %xmm3, (%r14,%rax,8)
    addq  $2, %rax
    jmp   .Ls_vec
.Ls_tail:
    cmpq  %rbx, %rax
    jge   .Ls_next
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%r14,%rax,8), %xmm2
    movsd %xmm2, (%r14,%rax,8)
    incq  %rax
.Ls_next:
    leaq  (%rdx,%rbx,8), %rdx    # rowA += m * 8
    incq  %rcx
    jmp   .Ls_row
.Ls_done:

    # ------------------------------------------------------------
    # Step 3: q[i] = dot(A[i, :], p)  for each row i  (q = A p)
    # ------------------------------------------------------------
    xorl  %ecx, %ecx             # i = 0
    movq  %r13, %rdx             # rowA = A
.Lq_row:
    cmpq  %r12, %rcx
    jge   .Lq_done

    xorpd %xmm0, %xmm0           # two-lane accumulator
    xorl  %eax, %eax             # j = 0
    movq  %rbx, %r8
    subq  $1, %r8                # r8 = m - 1
.Lq_vec:
    cmpq  %r8, %rax
    jge   .Lq_tail
    movupd (%rdx,%rax,8), %xmm1
    movupd (%rbp,%rax,8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq  $2, %rax
    jmp   .Lq_vec
.Lq_tail:
    cmpq  %rbx, %rax
    jge   .Lq_hsum
    movsd (%rdx,%rax,8), %xmm1
    movsd (%rbp,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
.Lq_hsum:
    movapd   %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1        # high lane -> low lane
    addsd    %xmm1, %xmm0
    movsd    %xmm0, (%r15,%rcx,8)

    leaq  (%rdx,%rbx,8), %rdx    # rowA += m * 8
    incq  %rcx
    jmp   .Lq_row
.Lq_done:

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
