    .text
    .globl  gemver
    .type   gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V: rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1,
#           rcx = v1, r8 = u2, r9 = v2,
#           stack (entry): w 8(%rsp), x 16(%rsp), y 24(%rsp), z 32(%rsp)
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    48(%rsp), %r10            # r10 = w
    movq    56(%rsp), %r11            # r11 = x
    movq    64(%rsp), %rbx            # rbx = y
    movq    72(%rsp), %r12            # r12 = z
    movq    %rdi, %r15
    andq    $-4, %r15                 # r15 = n & -4 (vector column limit)

    # ymm1 = beta in all four lanes (low lane of xmm1 stays beta)
    vunpcklpd %xmm1, %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    # ---------------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---------
    movq    %rsi, %r13                # r13 = &A[0][0]
    xorq    %r14, %r14                # i = 0
.Ls1_row:
    cmpq    %rdi, %r14
    jge     .Ls2_init
    vbroadcastsd (%rdx,%r14,8), %ymm4 # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm5  # u2[i]
    xorq    %rax, %rax                # j = 0
.Ls1_vec:
    cmpq    %r15, %rax
    jge     .Ls1_tail
    vmovupd (%r13,%rax,8), %ymm6
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  (%r9,%rax,8), %ymm5, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Ls1_vec
.Ls1_tail:
    cmpq    %rdi, %rax
    jge     .Ls1_next
    movsd   (%r13,%rax,8), %xmm6
    movsd   (%rdx,%r14,8), %xmm4
    mulsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm4, %xmm6
    movsd   (%r8,%r14,8), %xmm4
    mulsd   (%r9,%rax,8), %xmm4
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Ls1_tail
.Ls1_next:
    leaq    (%r13,%rdi,8), %r13       # next row of A
    addq    $1, %r14
    jmp     .Ls1_row

    # ---------------- Step 2: x[c] += beta * sum_r A[r][c] * y[r] ---------
    # row by row: x[c] += (beta * y[r]) * A[r][c]
.Ls2_init:
    movq    %rsi, %r13
    xorq    %r14, %r14
.Ls2_row:
    cmpq    %rdi, %r14
    jge     .Ls3_init
    vbroadcastsd (%rbx,%r14,8), %ymm4 # y[r]
    vmulpd  %ymm1, %ymm4, %ymm4       # t = beta * y[r] (all lanes)
    xorq    %rax, %rax
.Ls2_vec:
    cmpq    %r15, %rax
    jge     .Ls2_tail
    vmulpd  (%r13,%rax,8), %ymm4, %ymm3
    vaddpd  (%r11,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls2_vec
.Ls2_tail:
    cmpq    %rdi, %rax
    jge     .Ls2_next
    movsd   (%rbx,%r14,8), %xmm4      # y[r]
    mulsd   %xmm1, %xmm4              # beta * y[r]
    mulsd   (%r13,%rax,8), %xmm4      # t * A[r][c]
    addsd   (%r11,%rax,8), %xmm4
    movsd   %xmm4, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Ls2_tail
.Ls2_next:
    leaq    (%r13,%rdi,8), %r13
    addq    $1, %r14
    jmp     .Ls2_row

    # ---------------- Step 3: x[c] += z[c] --------------------------------
.Ls3_init:
    xorq    %rax, %rax
.Ls3_vec:
    cmpq    %r15, %rax
    jge     .Ls3_tail
    vmovupd (%r11,%rax,8), %ymm3
    vaddpd  (%r12,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls3_vec
.Ls3_tail:
    cmpq    %rdi, %rax
    jge     .Ls4_init
    movsd   (%r11,%rax,8), %xmm3
    addsd   (%r12,%rax,8), %xmm3
    movsd   %xmm3, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Ls3_tail

    # ---------------- Step 4: w[i] += alpha * sum_j A[i][j] * x[j] ---------
.Ls4_init:
    movq    %rsi, %r13
    xorq    %r14, %r14
.Ls4_row:
    cmpq    %rdi, %r14
    jge     .Ldone
    vxorpd  %ymm6, %ymm6, %ymm6       # 4-lane dot-product accumulator
    xorq    %rax, %rax
.Ls4_vec:
    cmpq    %r15, %rax
    jge     .Ls4_reduce
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    addq    $4, %rax
    jmp     .Ls4_vec
.Ls4_reduce:
    vextractf128 $1, %ymm6, %xmm5
    vaddpd  %xmm5, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6       # xmm6 = lane sum
.Ls4_tail:
    cmpq    %rdi, %rax
    jge     .Ls4_store
    movsd   (%r13,%rax,8), %xmm3
    mulsd   (%r11,%rax,8), %xmm3
    addsd   %xmm3, %xmm6
    addq    $1, %rax
    jmp     .Ls4_tail
.Ls4_store:
    mulsd   %xmm0, %xmm6              # alpha * dot
    addsd   (%r10,%r14,8), %xmm6
    movsd   %xmm6, (%r10,%r14,8)
    leaq    (%r13,%rdi,8), %r13
    addq    $1, %r14
    jmp     .Ls4_row

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
