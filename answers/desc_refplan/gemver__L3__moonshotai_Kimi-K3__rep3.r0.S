    .text
    .globl  gemver
    .type   gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
# rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
# xmm0 = alpha, xmm1 = beta
# w, x, y, z on stack at entry: 8/16/24/32(%rsp)
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10          # r10 = w
    movq    56(%rsp), %r11          # r11 = x
    movq    64(%rsp), %rbx          # rbx = y
    movq    72(%rsp), %r12          # r12 = z

    movq    %rdi, %r15
    andq    $-4, %r15               # r15 = n & -4 (vector limit)

    # ---------------- Step 1: A += u1*v1^T + u2*v2^T ----------------
    movq    %rsi, %r13              # r13 = &A[0][0]
    xorq    %r14, %r14              # i = 0
.Ls1_row:
    cmpq    %rdi, %r14
    jge     .Ls1_done
    vbroadcastsd (%rdx,%r14,8), %ymm4   # u1[i] in all lanes
    vbroadcastsd (%r8,%r14,8), %ymm5    # u2[i] in all lanes
    xorq    %rax, %rax              # j = 0
.Ls1_vec:
    cmpq    %r15, %rax
    jge     .Ls1_tail
    vmovupd (%r13,%rax,8), %ymm2        # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3        # v1[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%r9,%rax,8), %ymm3         # v2[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Ls1_vec
.Ls1_tail:
    cmpq    %rdi, %rax
    jge     .Ls1_next
    vmovsd  (%r13,%rax,8), %xmm2
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm4, %xmm3         # xmm4 low lane = u1[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r9,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm5, %xmm3         # xmm5 low lane = u2[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Ls1_tail
.Ls1_next:
    leaq    (%r13,%rdi,8), %r13         # next row of A
    incq    %r14
    jmp     .Ls1_row
.Ls1_done:

    # ---------------- Step 2: x += beta * A^T y ----------------
    movq    %rsi, %r13
    xorq    %r14, %r14              # r = 0
.Ls2_row:
    cmpq    %rdi, %r14
    jge     .Ls2_done
    vmulsd  (%rbx,%r14,8), %xmm1, %xmm6 # t = beta * y[r]
    vbroadcastsd %xmm6, %ymm6
    xorq    %rax, %rax              # c = 0
.Ls2_vec:
    cmpq    %r15, %rax
    jge     .Ls2_tail
    vmovupd (%r11,%rax,8), %ymm2        # x[c..c+3]
    vmovupd (%r13,%rax,8), %ymm3        # A[r][c..c+3]
    vmulpd  %ymm3, %ymm6, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls2_vec
.Ls2_tail:
    cmpq    %rdi, %rax
    jge     .Ls2_next
    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm6, %xmm3         # xmm6 low lane = t
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Ls2_tail
.Ls2_next:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Ls2_row
.Ls2_done:

    # ---------------- Step 3: x += z ----------------
    xorq    %rax, %rax
.Ls3_vec:
    cmpq    %r15, %rax
    jge     .Ls3_tail
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls3_vec
.Ls3_tail:
    cmpq    %rdi, %rax
    jge     .Ls3_done
    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Ls3_tail
.Ls3_done:

    # ---------------- Step 4: w += alpha * A x ----------------
    movq    %rsi, %r13
    xorq    %r14, %r14              # i = 0
.Ls4_row:
    cmpq    %rdi, %r14
    jge     .Ls4_done
    vxorpd  %ymm2, %ymm2, %ymm2         # accumulator = 0
    xorq    %rax, %rax              # j = 0
.Ls4_vec:
    cmpq    %r15, %rax
    jge     .Ls4_red
    vmovupd (%r13,%rax,8), %ymm3        # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm5        # x[j..j+3]
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Ls4_vec
.Ls4_red:                               # horizontal sum of ymm2 -> xmm2 low
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Ls4_tail:
    cmpq    %rdi, %rax
    jge     .Ls4_acc
    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%r11,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Ls4_tail
.Ls4_acc:
    vmulsd  %xmm2, %xmm0, %xmm3         # alpha * d
    vaddsd  (%r10,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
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
