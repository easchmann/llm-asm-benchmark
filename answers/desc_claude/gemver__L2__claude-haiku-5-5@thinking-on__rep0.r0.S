# gemver for x86-64 Linux, System V ABI, GNU as (AT&T syntax).
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Steps:
#   1. A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2. x[i]    += beta * sum_j A[j][i]*y[j] + z[i]
#   3. w[i]    += alpha * sum_j A[i][j]*x[j]
#
# Uses SSE2 packed (2-wide) arithmetic with scalar tails. No calls, no AVX-512.

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack arguments after 6 pushes (return address + 48 bytes):
    #   w = 56(%rsp), x = 64(%rsp), y = 72(%rsp), z = 80(%rsp)

    test %rdi, %rdi
    jle  .Lepilogue

    movapd %xmm0, %xmm14          # alpha
    movapd %xmm1, %xmm15          # beta
    mov    %rdi, %r12             # r12 = n
    lea    -1(%rdi), %r10         # r10 = n-1 (vector loop bound)
    mov    %rsi, %rbp             # rbp = A base
    mov    %rsi, %rbx             # rbx = current row of A (step 1)

    # ---------------- Step 1: A += u1*v1^T + u2*v2^T ----------------
    # rdx=u1, rcx=v1, r8=u2, r9=v2
    xor    %r13, %r13             # i = 0
.Lrow1:
    cmp    %r12, %r13
    jge    .Lrow1_end
    movsd  (%rdx,%r13,8), %xmm2   # u1[i]
    unpcklpd %xmm2, %xmm2         # broadcast
    movsd  (%r8,%r13,8), %xmm3    # u2[i]
    unpcklpd %xmm3, %xmm3         # broadcast
    xor    %rdi, %rdi             # j = 0
.Lvec1:
    cmp    %r10, %rdi
    jge    .Ltail1
    movupd (%rcx,%rdi,8), %xmm4   # v1[j..j+1]
    mulpd  %xmm2, %xmm4
    movupd (%r9,%rdi,8), %xmm5    # v2[j..j+1]
    mulpd  %xmm3, %xmm5
    addpd  %xmm5, %xmm4
    movupd (%rbx,%rdi,8), %xmm6   # A[i][j..j+1]
    addpd  %xmm4, %xmm6
    movupd %xmm6, (%rbx,%rdi,8)
    add    $2, %rdi
    jmp    .Lvec1
.Ltail1:
    cmp    %r12, %rdi
    jge    .Lrow1_next
    movsd  (%rcx,%rdi,8), %xmm4
    mulsd  %xmm2, %xmm4
    movsd  (%r9,%rdi,8), %xmm5
    mulsd  %xmm3, %xmm5
    addsd  %xmm5, %xmm4
    movsd  (%rbx,%rdi,8), %xmm6
    addsd  %xmm4, %xmm6
    movsd  %xmm6, (%rbx,%rdi,8)
.Lrow1_next:
    lea    (%rbx,%r12,8), %rbx    # next row
    inc    %r13
    jmp    .Lrow1
.Lrow1_end:

    # Load remaining stack arguments (rdx, r8, rcx, r9 are no longer needed)
    mov    56(%rsp), %rdx         # w
    mov    64(%rsp), %r13         # x
    mov    72(%rsp), %r14         # y
    mov    80(%rsp), %r15         # z

    # ---------------- Step 2a: x[i] += z[i] ----------------
    xor    %rdi, %rdi
.Lxz:
    cmp    %r12, %rdi
    jge    .Lxz_end
    movsd  (%r13,%rdi,8), %xmm4
    addsd  (%r15,%rdi,8), %xmm4
    movsd  %xmm4, (%r13,%rdi,8)
    inc    %rdi
    jmp    .Lxz
.Lxz_end:

    # ---------------- Step 2b: x[i] += beta * A[j][i] * y[j] ----------------
    mov    %rbp, %rbx             # row j of A
    xor    %rax, %rax             # j = 0
.Lj2:
    cmp    %r12, %rax
    jge    .Lj2_end
    movsd  (%r14,%rax,8), %xmm2   # y[j]
    mulsd  %xmm15, %xmm2          # s = beta * y[j]
    unpcklpd %xmm2, %xmm2
    xor    %rdi, %rdi             # i = 0
.Lvec2:
    cmp    %r10, %rdi
    jge    .Ltail2
    movupd (%rbx,%rdi,8), %xmm4   # A[j][i..i+1]
    mulpd  %xmm2, %xmm4
    movupd (%r13,%rdi,8), %xmm5   # x[i..i+1]
    addpd  %xmm4, %xmm5
    movupd %xmm5, (%r13,%rdi,8)
    add    $2, %rdi
    jmp    .Lvec2
.Ltail2:
    cmp    %r12, %rdi
    jge    .Lj2_next
    movsd  (%rbx,%rdi,8), %xmm4
    mulsd  %xmm2, %xmm4
    addsd  (%r13,%rdi,8), %xmm4
    movsd  %xmm4, (%r13,%rdi,8)
.Lj2_next:
    lea    (%rbx,%r12,8), %rbx
    inc    %rax
    jmp    .Lj2
.Lj2_end:

    # ---------------- Step 3: w[i] += alpha * sum_j A[i][j]*x[j] ----------------
    mov    %rbp, %rbx             # row i of A
    xor    %rax, %rax             # i = 0
.Li3:
    cmp    %r12, %rax
    jge    .Li3_end
    xorpd  %xmm6, %xmm6           # packed accumulator
    xor    %rdi, %rdi             # j = 0
.Lvec3:
    cmp    %r10, %rdi
    jge    .Ltail3
    movupd (%rbx,%rdi,8), %xmm4   # A[i][j..j+1]
    movupd (%r13,%rdi,8), %xmm5   # x[j..j+1]
    mulpd  %xmm5, %xmm4
    addpd  %xmm4, %xmm6
    add    $2, %rdi
    jmp    .Lvec3
.Ltail3:
    cmp    %r12, %rdi
    jge    .Lhsum3
    movsd  (%rbx,%rdi,8), %xmm4
    mulsd  (%r13,%rdi,8), %xmm4
    addsd  %xmm4, %xmm6
.Lhsum3:
    movapd %xmm6, %xmm4
    unpckhpd %xmm4, %xmm4         # high lane -> low lane
    addsd  %xmm4, %xmm6           # xmm6 low = dot product
    mulsd  %xmm14, %xmm6          # alpha * dot
    addsd  (%rdx,%rax,8), %xmm6   # + w[i]
    movsd  %xmm6, (%rdx,%rax,8)
    lea    (%rbx,%r12,8), %rbx
    inc    %rax
    jmp    .Li3
.Li3_end:

.Lepilogue:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
