    .text
    .globl  gemver
    .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2, xmm0=alpha, xmm1=beta
#       w, x, y, z on stack (8, 16, 24, 32 above rsp at entry).
# After 5 pushes: w=48(%rsp), x=56(%rsp), y=64(%rsp), z=72(%rsp).
#   r10=w, r11=x, rbx=y, r12=z, r13=current A row, r14=row index,
#   rax=column index, r15=n&-4.  xmm0=alpha, xmm1=beta kept live.

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10          # w
    movq    56(%rsp), %r11          # x
    movq    64(%rsp), %rbx          # y
    movq    72(%rsp), %r12          # z

    movq    %rdi, %r15
    andq    $-4, %r15               # r15 = n rounded down to multiple of 4

# ---------- Step 1: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j] ----------
    movq    %rsi, %r13              # row pointer = A
    xorq    %r14, %r14              # i = 0
.Ls1_row:
    cmpq    %rdi, %r14
    jge     .Ls1_done
    vbroadcastsd (%rdx,%r14,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm3    # u2[i]
    xorq    %rax, %rax                  # j = 0
.Ls1_vec:
    cmpq    %r15, %rax
    jge     .Ls1_tail
    vmovupd (%rcx,%rax,8), %ymm4        # v1[j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm4         # u1[i]*v1[j]
    vmovupd (%r13,%rax,8), %ymm6        # A[i][j..j+3]
    vaddpd  %ymm4, %ymm6, %ymm6         # A + u1*v1
    vmovupd (%r9,%rax,8), %ymm5         # v2[j..j+3]
    vmulpd  %ymm5, %ymm3, %ymm5         # u2[i]*v2[j]
    vaddpd  %ymm5, %ymm6, %ymm6         # (A + u1*v1) + u2*v2
    vmovupd %ymm6, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Ls1_vec
.Ls1_tail:
    cmpq    %rdi, %rax
    jge     .Ls1_next
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm4         # low lane of xmm2 = u1[i]
    vmovsd  (%r13,%rax,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm5         # low lane of xmm3 = u2[i]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Ls1_tail
.Ls1_next:
    leaq    (%r13,%rdi,8), %r13         # advance one row (8*n bytes)
    addq    $1, %r14
    jmp     .Ls1_row
.Ls1_done:

# ---------- Step 2: x[c] = x[c] + (beta*A[r][c])*y[r]  (uses updated A) ------
    movq    %rsi, %r13                  # row pointer = A
    xorq    %r14, %r14                  # r = 0
    vbroadcastsd %xmm1, %ymm7           # beta in all 4 lanes
.Ls2_row:
    cmpq    %rdi, %r14
    jge     .Ls2_done
    vbroadcastsd (%rbx,%r14,8), %ymm3   # y[r]
    xorq    %rax, %rax                  # c = 0
.Ls2_vec:
    cmpq    %r15, %rax
    jge     .Ls2_tail
    vmovupd (%r13,%rax,8), %ymm4        # A[r][c..c+3]
    vmulpd  %ymm4, %ymm7, %ymm4         # beta*A
    vmulpd  %ymm3, %ymm4, %ymm4         # (beta*A)*y[r]
    vmovupd (%r11,%rax,8), %ymm6        # x[c..c+3]
    vaddpd  %ymm4, %ymm6, %ymm6         # x + term
    vmovupd %ymm6, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls2_vec
.Ls2_tail:
    cmpq    %rdi, %rax
    jge     .Ls2_next
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm4         # beta*A
    vmulsd  %xmm3, %xmm4, %xmm4         # (beta*A)*y[r]; xmm3 low = y[r]
    vmovsd  (%r11,%rax,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Ls2_tail
.Ls2_next:
    leaq    (%r13,%rdi,8), %r13
    addq    $1, %r14
    jmp     .Ls2_row
.Ls2_done:

# ---------- Step 3: x[c] = x[c] + z[c] ----------
    xorq    %rax, %rax                  # c = 0
.Ls3_vec:
    cmpq    %r15, %rax
    jge     .Ls3_tail
    vmovupd (%r12,%rax,8), %ymm4        # z[c..c+3]
    vmovupd (%r11,%rax,8), %ymm6        # x[c..c+3]
    vaddpd  %ymm4, %ymm6, %ymm6         # x + z
    vmovupd %ymm6, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls3_vec
.Ls3_tail:
    cmpq    %rdi, %rax
    jge     .Ls3_done
    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%r11,%rax,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Ls3_tail
.Ls3_done:

# ---------- Step 4: w[i] = w[i] + sum_j (alpha*A[i][j])*x[j] ----------
    movq    %rsi, %r13                  # row pointer = A
    xorq    %r14, %r14                  # i = 0
    vbroadcastsd %xmm0, %ymm7           # alpha in all 4 lanes
.Ls4_row:
    cmpq    %rdi, %r14
    jge     .Ls4_done
    vxorpd  %ymm2, %ymm2, %ymm2         # 4-lane accumulator
    xorq    %rax, %rax                  # j = 0
.Ls4_vec:
    cmpq    %r15, %rax
    jge     .Ls4_hsum
    vmovupd (%r13,%rax,8), %ymm4        # A[i][j..j+3]
    vmulpd  %ymm4, %ymm7, %ymm4         # alpha*A
    vmovupd (%r11,%rax,8), %ymm5        # x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4         # (alpha*A)*x
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Ls4_vec
.Ls4_hsum:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2         # fold 256 -> 128
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2         # scalar partial sum in xmm2 low
.Ls4_tail:
    cmpq    %rdi, %rax
    jge     .Ls4_store
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm0, %xmm4         # alpha*A
    vmovsd  (%r11,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4         # (alpha*A)*x[j]
    vaddsd  %xmm4, %xmm2, %xmm2
    addq    $1, %rax
    jmp     .Ls4_tail
.Ls4_store:
    vmovsd  (%r10,%r14,8), %xmm6        # w[i]
    vaddsd  %xmm2, %xmm6, %xmm6         # w[i] + sum
    vmovsd  %xmm6, (%r10,%r14,8)
    leaq    (%r13,%rdi,8), %r13
    addq    $1, %r14
    jmp     .Ls4_row
.Ls4_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
