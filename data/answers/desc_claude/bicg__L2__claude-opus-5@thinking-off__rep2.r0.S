    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# s[0..m-1] = A^T r   (s = 0; s[j] += A[i*m+j]*r[i])
# q[0..n-1] = A p     (q[i]  = sum_j A[i*m+j]*p[j])
#
# Both are fused into a single streaming pass over A, one row at a time.

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r10          # r10 = r

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    leaq    0(,%rdi,8), %r14        # r14 = m*8 : row stride / row byte length
    movq    %rdi, %r15
    andq    $-4, %r15
    shlq    $3, %r15                # r15 = (m & ~3)*8 : vector trip count

    # ---------------- s[] = 0 ----------------
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    cmpq    $0, %r15
    je      .Lzero_tail
.Lzero_loop:
    vmovupd %ymm0, (%rcx,%rax)
    addq    $32, %rax
    cmpq    %r15, %rax
    jb      .Lzero_loop
.Lzero_tail:
    cmpq    %r14, %rax
    jae     .Lzero_done
.Lzero_tail_loop:
    vmovsd  %xmm0, (%rcx,%rax)
    addq    $8, %rax
    cmpq    %r14, %rax
    jb      .Lzero_tail_loop
.Lzero_done:

    # ---------------- rows ----------------
    movq    %rdx, %r12              # r12 = &A[i*m]
    xorq    %r13, %r13              # r13 = i

.Lrow_loop:
    vbroadcastsd (%r10,%r13,8), %ymm3   # ymm3 = r[i] (xmm3 low = r[i])
    vxorpd  %xmm2, %xmm2, %xmm2         # q accumulator
    xorq    %rbx, %rbx                  # byte offset into row / p / s

    cmpq    $0, %r15
    je      .Lcol_reduce

.Lcol_loop:
    vmovupd (%r12,%rbx), %ymm0          # a  = A[i][j..j+3]
    vmovupd (%r9,%rbx), %ymm1           # p[j..j+3]
    vmovupd (%rcx,%rbx), %ymm4          # s[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2         # qacc += a*p
    vmulpd  %ymm3, %ymm0, %ymm0         # a*r[i]
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rbx)          # s[j..j+3] += a*r[i]
    addq    $32, %rbx
    cmpq    %r15, %rbx
    jb      .Lcol_loop

.Lcol_reduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2         # xmm2 low = partial q[i]

    cmpq    %r14, %rbx
    jae     .Lrow_store
.Lcol_tail_loop:
    vmovsd  (%r12,%rbx), %xmm0          # a
    vmovsd  (%r9,%rbx), %xmm1           # p[j]
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm3, %xmm0, %xmm0         # a*r[i]
    vmovsd  (%rcx,%rbx), %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rbx)
    addq    $8, %rbx
    cmpq    %r14, %rbx
    jb      .Lcol_tail_loop

.Lrow_store:
    vmovsd  %xmm2, (%r8,%r13,8)         # q[i]
    addq    %r14, %r12
    incq    %r13
    cmpq    %rsi, %r13
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
