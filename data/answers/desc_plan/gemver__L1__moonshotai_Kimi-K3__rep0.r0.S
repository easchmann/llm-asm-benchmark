# gemver.S
#
# x86-64 implementation of:
#
#   void gemver(long n, double alpha, double beta, double *A,
#               const double *u1, const double *v1,
#               const double *u2, const double *v2,
#               double *w, double *x, const double *y, const double *z)
#
# Semantics:
#   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]          (pass 1)
#   x[i]    += beta * sum_j A[j][i]*y[j]          (pass 2, loop-interchanged:
#                                                  outer j, inner i, so both A and x
#                                                  are accessed with unit stride)
#   x[i]    += z[i]                               (pass 3)
#   w[i]    += alpha * sum_j A[i][j]*x[j]         (pass 4)
#
# System V AMD64 / GNU as / AT&T syntax.  AVX (256-bit) with scalar VEX
# tails; no alignment assumptions; no calls (leaf function).
#
# Incoming arguments:
#   rdi = n        xmm0 = alpha      xmm1 = beta
#   rsi = A        rdx = u1          rcx = v1
#   r8  = u2       r9  = v2
#   [rsp+8] = w    [rsp+16] = x      [rsp+24] = y    [rsp+32] = z  (at entry)
#
# Register allocation after the prologue:
#   rbx = n                  rbp = (n>>2)<<5   vector byte bound
#   r11 = 8*n                byte size of one row / scalar loop bound
#   rsi=A  rdx=u1  rcx=v1  r8=u2  r9=v2  r12=w  r13=x  r14=y  r15=z
#   rdi = outer index (i, or j in pass 2)
#   rax = inner byte offset
#   r10 = current row pointer of A
#   ymm14 = alpha x4        ymm15 = beta x4
#   ymm0-ymm5 = scratch

    .text
    .globl  gemver
    .type   gemver, @function

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # stack arguments, offsets shifted by the 48 bytes of pushes
    movq    56(%rsp), %r12              # w
    movq    64(%rsp), %r13              # x
    movq    72(%rsp), %r14              # y
    movq    80(%rsp), %r15              # z
    movq    %rdi, %rbx                  # n

    leaq    0(,%rdi,8), %r11            # r11 = 8*n
    movq    %rdi, %rbp
    shrq    $2, %rbp
    shlq    $5, %rbp                    # rbp = (n>>2)<<5

    # spill alpha/beta to the red zone and broadcast
    vmovsd  %xmm0, -8(%rsp)
    vmovsd  %xmm1, -16(%rsp)
    vbroadcastsd -8(%rsp), %ymm14       # alpha x4
    vbroadcastsd -16(%rsp), %ymm15      # beta  x4

# ----------------------------------------------------------------------
# Pass 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ----------------------------------------------------------------------
    movq    %rsi, %r10                  # r10 = &A[0][0]
    xorl    %edi, %edi                  # i = 0

.p1_row:
    vbroadcastsd (%rdx,%rdi,8), %ymm4   # y4 = u1[i] x4
    vbroadcastsd (%r8,%rdi,8), %ymm5    # y5 = u2[i] x4
    xorl    %eax, %eax

.p1_vec:
    cmpq    %rbp, %rax
    jae     .p1_tail
    vmovupd (%r10,%rax), %ymm0          # A[i][j..j+3]
    vmovupd (%rcx,%rax), %ymm1          # v1
    vmovupd (%r9,%rax), %ymm2           # v2
    vmulpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm5, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax)
    addq    $32, %rax
    jmp     .p1_vec

.p1_tail:
    cmpq    %r11, %rax
    jae     .p1_next
    vmovsd  (%r10,%rax), %xmm0
    vmovsd  (%rcx,%rax), %xmm1
    vmovsd  (%r9,%rax), %xmm2
    vmulsd  %xmm1, %xmm4, %xmm1         # x4 low lane = u1[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm5, %xmm2         # x5 low lane = u2[i]
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax)
    addq    $8, %rax
    jmp     .p1_tail

.p1_next:
    addq    %r11, %r10
    incq    %rdi
    cmpq    %rbx, %rdi
    jb      .p1_row

# ----------------------------------------------------------------------
# Pass 2 (interchanged): for j: for i: x[i] += beta*y[j]*A[j][i]
# ----------------------------------------------------------------------
    movq    %rsi, %r10                  # r10 = &A[0][0]
    xorl    %edi, %edi                  # j = 0

.p2_row:
    vbroadcastsd (%r14,%rdi,8), %ymm4   # y[j] x4
    vmulpd  %ymm15, %ymm4, %ymm4        # beta*y[j] x4
    xorl    %eax, %eax

.p2_vec:
    cmpq    %rbp, %rax
    jae     .p2_tail
    vmovupd (%r13,%rax), %ymm0          # x[i..i+3]
    vmovupd (%r10,%rax), %ymm1          # A[j][i..i+3]
    vmulpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax)
    addq    $32, %rax
    jmp     .p2_vec

.p2_tail:
    cmpq    %r11, %rax
    jae     .p2_next
    vmovsd  (%r13,%rax), %xmm0
    vmovsd  (%r10,%rax), %xmm1
    vmulsd  %xmm1, %xmm4, %xmm1         # x4 low lane = beta*y[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax)
    addq    $8, %rax
    jmp     .p2_tail

.p2_next:
    addq    %r11, %r10
    incq    %rdi
    cmpq    %rbx, %rdi
    jb      .p2_row

# ----------------------------------------------------------------------
# Pass 3: x[i] += z[i]
# ----------------------------------------------------------------------
    xorl    %eax, %eax

.p3_vec:
    cmpq    %rbp, %rax
    jae     .p3_tail
    vmovupd (%r13,%rax), %ymm0
    vmovupd (%r15,%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax)
    addq    $32, %rax
    jmp     .p3_vec

.p3_tail:
    cmpq    %r11, %rax
    jae     .p3_done
    vmovsd  (%r13,%rax), %xmm0
    vmovsd  (%r15,%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax)
    addq    $8, %rax
    jmp     .p3_tail

.p3_done:

# ----------------------------------------------------------------------
# Pass 4: w[i] += alpha * sum_j A[i][j]*x[j]
# ----------------------------------------------------------------------
    movq    %rsi, %r10                  # r10 = &A[0][0]
    xorl    %edi, %edi                  # i = 0

.p4_row:
    vxorpd  %ymm0, %ymm0, %ymm0         # 4-lane partial sums
    xorl    %eax, %eax

.p4_vec:
    cmpq    %rbp, %rax
    jae     .p4_reduce
    vmovupd (%r10,%rax), %ymm1          # A[i][j..j+3]
    vmovupd (%r13,%rax), %ymm2          # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    jmp     .p4_vec

.p4_reduce:
    # fold ymm0 down to a scalar in xmm0 BEFORE the scalar tail, because
    # any VEX scalar op writing xmm0 would zero the upper half of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.p4_tail:
    cmpq    %r11, %rax
    jae     .p4_store
    vmovsd  (%r10,%rax), %xmm1
    vmovsd  (%r13,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    jmp     .p4_tail

.p4_store:
    vmulsd  %xmm14, %xmm0, %xmm0        # alpha * dot
    vmovsd  (%r12,%rdi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rdi,8)        # w[i] += ...
    addq    %r11, %r10
    incq    %rdi
    cmpq    %rbx, %rdi
    jb      .p4_row

# ----------------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
