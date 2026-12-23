# gemver: void gemver(long n, double alpha, double beta,
#                     double *A, const double *u1, const double *v1,
#                     const double *u2, const double *v2,
#                     double *w, double *x, const double *y, const double *z)
#
#   Step 1: A = A + u1*v1^T + u2*v2^T          (row-wise, rank-2 update)
#   Step 2: x = x + z;  x = x + beta*A^T*y     (loop-interchanged, row-wise)
#   Step 3: w = w + alpha*A*x                  (row-wise dot products)
#
# System V AMD64 argument layout on entry:
#   rdi = n      rsi = A      rdx = u1     rcx = v1     r8 = u2     r9 = v2
#   xmm0 = alpha             xmm1 = beta
#   [rsp+8] = w  [rsp+16] = x  [rsp+24] = y  [rsp+32] = z
#
# Register usage after prologue:
#   rbx = n        r12 = A      r13 = w     r14 = x     r15 = y
#   rsi = n4 = n & -4 (vector inner-loop bound),  r10 = 8*n (row stride)
#   rax = outer index,  rdi = inner index,  r11 = current row pointer
#   rdx/rcx/r8/r9 = u1/v1/u2/v2 in step 1; rdx = z in step 2a
#   xmm0 = alpha, xmm1 = beta (preserved for the whole function)

    .text
    .globl  gemver
    .type   gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              # rbx = n
    movq    %rsi, %r12              # r12 = A
    movq    16(%rbp), %r13          # r13 = w
    movq    24(%rbp), %r14          # r14 = x
    movq    32(%rbp), %r15          # r15 = y

    movq    %rbx, %rsi
    andq    $-4, %rsi               # rsi = n4 = n & -4
    leaq    0(,%rbx,8), %r10        # r10 = 8*n (row stride in bytes)

# ---------------------------------------------------------------------------
# Step 1: A = A + u1*v1^T + u2*v2^T
# for i: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# rdx = u1, rcx = v1, r8 = u2, r9 = v2
# ---------------------------------------------------------------------------
    xorl    %eax, %eax              # i = 0
    movq    %r12, %r11              # row pointer = A
.Ls1_outer:
    cmpq    %rbx, %rax
    jge     .Ls1_done

    vbroadcastsd (%rdx,%rax,8), %ymm2   # ymm2 = u1[i] (all lanes)
    vbroadcastsd (%r8,%rax,8), %ymm3    # ymm3 = u2[i] (all lanes)

    xorl    %edi, %edi              # j = 0
.Ls1_vec:                           # vector main loop, 4 doubles/iter
    cmpq    %rsi, %rdi
    jge     .Ls1_tail
    vmovupd (%r11,%rdi,8), %ymm4    # A[i][j..j+3]
    vmovupd (%rcx,%rdi,8), %ymm5    # v1[j..j+3]
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rdi,8), %ymm5     # v2[j..j+3]
    vmulpd  %ymm5, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdi,8)
    addq    $4, %rdi
    jmp     .Ls1_vec
.Ls1_tail:                          # scalar tail, n4 .. n-1
    cmpq    %rbx, %rdi
    jge     .Ls1_next
    vmovsd  (%r11,%rdi,8), %xmm4
    vmovsd  (%rcx,%rdi,8), %xmm5    # low lane of xmm2/xmm3 = u1[i]/u2[i]
    vmulsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r9,%rdi,8), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rdi,8)
    addq    $1, %rdi
    jmp     .Ls1_tail
.Ls1_next:
    addq    %r10, %r11              # advance to next row
    addq    $1, %rax
    jmp     .Ls1_outer
.Ls1_done:

# ---------------------------------------------------------------------------
# Step 2a: x = x + z
# rdx = z (reloaded from stack)
# ---------------------------------------------------------------------------
    movq    40(%rbp), %rdx          # rdx = z
    xorl    %edi, %edi              # i = 0
.Ls2a_vec:
    cmpq    %rsi, %rdi
    jge     .Ls2a_tail
    vmovupd (%r14,%rdi,8), %ymm4    # x[i..i+3]
    vmovupd (%rdx,%rdi,8), %ymm5    # z[i..i+3]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rdi,8)
    addq    $4, %rdi
    jmp     .Ls2a_vec
.Ls2a_tail:
    cmpq    %rbx, %rdi
    jge     .Ls2a_done
    vmovsd  (%r14,%rdi,8), %xmm4
    vmovsd  (%rdx,%rdi,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rdi,8)
    addq    $1, %rdi
    jmp     .Ls2a_tail
.Ls2a_done:

# ---------------------------------------------------------------------------
# Step 2b: x = x + beta*A^T*y
# loop-interchanged: for j (rows of A): coeff = beta*y[j];
#                    for i: x[i] += coeff * A[j][i]
# ---------------------------------------------------------------------------
    xorl    %eax, %eax              # j = 0
    movq    %r12, %r11              # row pointer = A
.Ls2b_outer:
    cmpq    %rbx, %rax
    jge     .Ls2b_done

    vmovsd  (%r15,%rax,8), %xmm2    # y[j]
    vmulsd  %xmm1, %xmm2, %xmm2     # coeff = beta*y[j]
    vbroadcastsd %xmm2, %ymm2       # broadcast coeff

    xorl    %edi, %edi              # i = 0
.Ls2b_vec:
    cmpq    %rsi, %rdi
    jge     .Ls2b_tail
    vmovupd (%r14,%rdi,8), %ymm4    # x[i..i+3]
    vmovupd (%r11,%rdi,8), %ymm5    # A[j][i..i+3]
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rdi,8)
    addq    $4, %rdi
    jmp     .Ls2b_vec
.Ls2b_tail:
    cmpq    %rbx, %rdi
    jge     .Ls2b_next
    vmovsd  (%r14,%rdi,8), %xmm4
    vmovsd  (%r11,%rdi,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5     # low lane of xmm2 = coeff
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rdi,8)
    addq    $1, %rdi
    jmp     .Ls2b_tail
.Ls2b_next:
    addq    %r10, %r11
    addq    $1, %rax
    jmp     .Ls2b_outer
.Ls2b_done:

# ---------------------------------------------------------------------------
# Step 3: w = w + alpha*A*x
# for i: w[i] += alpha * dot(A[i][*], x)
# ---------------------------------------------------------------------------
    xorl    %eax, %eax              # i = 0
    movq    %r12, %r11              # row pointer = A
.Ls3_outer:
    cmpq    %rbx, %rax
    jge     .Ls3_done

    vxorpd  %ymm3, %ymm3, %ymm3     # 4-lane dot product accumulator

    xorl    %edi, %edi              # j = 0
.Ls3_vec:
    cmpq    %rsi, %rdi
    jge     .Ls3_tailprep
    vmovupd (%r11,%rdi,8), %ymm4    # A[i][j..j+3]
    vmovupd (%r14,%rdi,8), %ymm5    # x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rdi
    jmp     .Ls3_vec
.Ls3_tailprep:
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar tail accumulator
.Ls3_tail:
    cmpq    %rbx, %rdi
    jge     .Ls3_reduce
    vmovsd  (%r11,%rdi,8), %xmm4
    vmovsd  (%r14,%rdi,8), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    addq    $1, %rdi
    jmp     .Ls3_tail
.Ls3_reduce:                        # horizontal sum of ymm3 -> low of xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3     # xmm3[0] = sum of the 4 lanes
    vaddsd  %xmm5, %xmm3, %xmm3     # + scalar tail
    vmulsd  %xmm0, %xmm3, %xmm3     # * alpha
    vmovsd  (%r13,%rax,8), %xmm7    # w[i]
    vaddsd  %xmm3, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rax,8)    # w[i] += alpha*dot

    addq    %r10, %r11
    addq    $1, %rax
    jmp     .Ls3_outer
.Ls3_done:

# ---------------------------------------------------------------------------
# Epilogue
# ---------------------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
