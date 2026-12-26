    .text
    .globl gemver
    .type gemver, @function
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 arguments:
#   rdi = n          xmm0 = alpha     xmm1 = beta
#   rsi = A          rdx  = u1        rcx  = v1
#   r8  = u2         r9   = v2
#   stack: [rbp+16] = w, [rbp+24] = x, [rbp+32] = y, [rbp+40] = z
#
gemver:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  16(%rbp), %r10              # r10 = w
    movq  24(%rbp), %r11              # r11 = x
    movq  32(%rbp), %r12              # r12 = y
    movq  40(%rbp), %r13              # r13 = z

    # ymm2 = { beta, beta, beta, beta }
    vunpcklpd %xmm1, %xmm1, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    # ------------------------------------------------------------------
    # Step 1: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    xorq  %rbx, %rbx                  # i = 0
.Ls1_outer:
    cmpq  %rdi, %rbx
    jge   .Ls1_done
    vbroadcastsd (%rdx,%rbx,8), %ymm4  # ymm4 = u1[i] x4
    vbroadcastsd (%r8,%rbx,8),  %ymm5  # ymm5 = u2[i] x4
    movq  %rbx, %rax
    imulq %rdi, %rax
    leaq  (%rsi,%rax,8), %r14          # r14 = &A[i*n]
    xorq  %r15, %r15                   # j = 0
.Ls1_vec:
    movq  %rdi, %rax
    subq  %r15, %rax
    cmpq  $4, %rax
    jl    .Ls1_tail
    vmovupd (%rcx,%r15,8), %ymm6       # v1[j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6        # u1[i]*v1[j]
    vmovupd (%r9,%r15,8),  %ymm7       # v2[j..j+3]
    vmulpd  %ymm5, %ymm7, %ymm7        # u2[i]*v2[j]
    vmovupd (%r14,%r15,8), %ymm8
    vaddpd  %ymm6, %ymm8, %ymm8        # A + u1*v1
    vaddpd  %ymm7, %ymm8, %ymm8        #   + u2*v2
    vmovupd %ymm8, (%r14,%r15,8)
    addq  $4, %r15
    jmp   .Ls1_vec
.Ls1_tail:
    cmpq  %rdi, %r15
    jge   .Ls1_next
    vmovsd (%rcx,%r15,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vmovsd (%r9,%r15,8),  %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vmovsd (%r14,%r15,8), %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  %xmm8, (%r14,%r15,8)
    incq  %r15
    jmp   .Ls1_tail
.Ls1_next:
    incq  %rbx
    jmp   .Ls1_outer
.Ls1_done:

    # ------------------------------------------------------------------
    # Step 2: x[i] = x[i] + beta * A[j*n+i] * y[j]
    # Swap loop nest (no aliasing): iterate rows j, vectorize over i.
    # For each i the updates still occur in j = 0..n-1 order.
    # ------------------------------------------------------------------
    xorq  %rbx, %rbx                  # j = 0
.Ls2_outer:
    cmpq  %rdi, %rbx
    jge   .Ls2_done
    vbroadcastsd (%r12,%rbx,8), %ymm5  # ymm5 = y[j] x4
    movq  %rbx, %rax
    imulq %rdi, %rax
    leaq  (%rsi,%rax,8), %r14          # r14 = &A[j*n]
    xorq  %r15, %r15                   # i = 0
.Ls2_vec:
    movq  %rdi, %rax
    subq  %r15, %rax
    cmpq  $4, %rax
    jl    .Ls2_tail
    vmovupd (%r14,%r15,8), %ymm6       # A[j][i..i+3]
    vmulpd  %ymm2, %ymm6, %ymm6        # beta * A
    vmulpd  %ymm5, %ymm6, %ymm6        # (beta*A) * y[j]
    vmovupd (%r11,%r15,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r11,%r15,8)
    addq  $4, %r15
    jmp   .Ls2_vec
.Ls2_tail:
    cmpq  %rdi, %r15
    jge   .Ls2_next
    vmovsd (%r14,%r15,8), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vmovsd (%r11,%r15,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r11,%r15,8)
    incq  %r15
    jmp   .Ls2_tail
.Ls2_next:
    incq  %rbx
    jmp   .Ls2_outer
.Ls2_done:

    # ------------------------------------------------------------------
    # Step 3: x[i] = x[i] + z[i]
    # ------------------------------------------------------------------
    xorq  %r15, %r15                  # i = 0
.Ls3_vec:
    movq  %rdi, %rax
    subq  %r15, %rax
    cmpq  $4, %rax
    jl    .Ls3_tail
    vmovupd (%r11,%r15,8), %ymm6
    vaddpd  (%r13,%r15,8), %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%r15,8)
    addq  $4, %r15
    jmp   .Ls3_vec
.Ls3_tail:
    cmpq  %rdi, %r15
    jge   .Ls3_done
    vmovsd (%r11,%r15,8), %xmm6
    vaddsd  (%r13,%r15,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%r15,8)
    incq  %r15
    jmp   .Ls3_tail
.Ls3_done:

    # ------------------------------------------------------------------
    # Step 4: w[i] = w[i] + alpha * A[i*n+j] * x[j]
    # Scalar inner loop keeps the exact original summation order.
    # ------------------------------------------------------------------
    xorq  %rbx, %rbx                  # i = 0
.Ls4_outer:
    cmpq  %rdi, %rbx
    jge   .Ls4_done
    movq  %rbx, %rax
    imulq %rdi, %rax
    leaq  (%rsi,%rax,8), %r14          # r14 = &A[i*n]
    vmovsd (%r10,%rbx,8), %xmm6        # acc = w[i]
    xorq  %r15, %r15                   # j = 0
.Ls4_inner:
    cmpq  %rdi, %r15
    jge   .Ls4_store
    vmovsd (%r14,%r15,8), %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7        # alpha * A[i][j]
    vmulsd  (%r11,%r15,8), %xmm7, %xmm7  # (alpha*A) * x[j]
    vaddsd  %xmm7, %xmm6, %xmm6
    incq  %r15
    jmp   .Ls4_inner
.Ls4_store:
    vmovsd  %xmm6, (%r10,%rbx,8)
    incq  %rbx
    jmp   .Ls4_outer
.Ls4_done:

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
