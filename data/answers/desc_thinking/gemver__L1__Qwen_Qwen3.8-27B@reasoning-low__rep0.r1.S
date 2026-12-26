.text
.globl gemver
.type gemver, @function
.size gemver, .-gemver

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V x86-64 calling convention:
#   %rdi  = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx  = A
#   %rcx  = u1
#   %r8   = v1
#   %r9   = u2
#   [rsp+8]  = v2
#   [rsp+16] = w
#   [rsp+24] = x
#   [rsp+32] = y
#   [rsp+40] = z

gemver:
    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    subq   $40, %rsp

    # Save alpha, beta to stack (rsp is 16-byte aligned here)
    movaps %xmm0, (%rsp)
    movaps %xmm1, 16(%rsp)

    # Register assignments
    # r12 = n, r13 = A, r14 = u1, r15 = v1
    # r10 = v2, r11 = w, rbx = x, rcx = y, r8 = z
    # u2 pointer stored at 32(%rsp) to free up a register
    movq   %r9, 32(%rsp)         # save u2 pointer
    movq   %rdi, %r12            # r12 = n
    movq   %rdx, %r13            # r13 = A
    movq   %rcx, %r14            # r14 = u1
    movq   %r8,  %r15            # r15 = v1
    movq   96(%rsp),  %r10       # r10 = v2
    movq   104(%rsp), %r11       # r11 = w
    movq   112(%rsp), %rbx       # rbx = x
    movq   120(%rsp), %rcx       # rcx = y
    movq   128(%rsp), %r8        # r8  = z

    # ============================================================
    # STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    testq  %r12, %r12
    jz     .Lskip1

    movq   %r12, %r9
.Lstep1_outer:
    decq   %r9                   # r9 = i
    movq   %r9, %rax
    imulq  %r12, %rax           # rax = i * n
    leaq   (%r13, %rax, 8), %rsi  # rsi = &A[i][0]

    # Broadcast u1[i] and u2[i]
    movsd  (%r14, %r9, 8), %xmm0
    movddup %xmm0, %ymm0
    movq   32(%rsp), %rax
    movsd  (%rax, %r9, 8), %xmm1
    movddup %xmm1, %ymm1

    # Vector part: 8 doubles at a time
    movq   %r12, %rdx
    shrq   $3, %rdx
    salq   $3, %rdx              # rdx = (n/8)*8
    movq   %rdx, %rbp
    shrq   $3, %rbp              # rbp = number of 8-element iterations
    xorq   %rdi, %rdi            # rdi = element offset (0)

.Lstep1_vec:
    vmovupd (%r15, %rdi, 8), %ymm2
    vmovupd (%r10, %rdi, 8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, (%rsi, %rdi, 8), %ymm2
    vmovupd %ymm2, (%rsi, %rdi, 8)
    addq   $8, %rdi
    decq   %rbp
    jnz    .Lstep1_vec

    # Scalar remainder
    movq   %r12, %rbp
    subq   %rdx, %rbp
.Lstep1_rem:
    testq  %rbp, %rbp
    jz     .Lstep1_rem_done
    movsd  (%r15, %rdi, 8), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  (%r10, %rdi, 8), %xmm3
    mulsd  %xmm1, %xmm3
    addsd  %xmm3, %xmm2
    addsd  %xmm2, (%rsi, %rdi, 8)
    addq   $8, %rdi
    decq   %rbp
    jnz    .Lstep1_rem
.Lstep1_rem_done:

    cmpq   $0, %r9
    jne    .Lstep1_outer
.Lskip1:

    # ============================================================
    # STEP 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ============================================================
    testq  %r12, %r12
    jz     .Lskip2

    movq   %r12, %r9
.Lstep2_outer:
    decq   %r9                   # r9 = i
    leaq   (%r13, %r9, 8), %rsi  # rsi = &A[0*n + i] = A + i*8
    movq   %r12, %rdx
    salq   $3, %rdx              # rdx = n*8 (stride in bytes)

    xorpd  %xmm0, %xmm0          # accumulator
    leaq   (%rcx), %rdi          # rdi = &y[0]
    movq   %r12, %rbp            # rbp = n (loop count)

.Lstep2_inner:
    movsd  (%rsi), %xmm1
    mulsd  (%rdi), %xmm1
    addsd  %xmm1, %xmm0
    addq   %rdx, %rsi
    addq   $8, %rdi
    decq   %rbp
    jnz    .Lstep2_inner

    mulsd  16(%rsp), %xmm0       # * beta
    addsd  %xmm0, (%rbx, %r9, 8)  # x[i] += beta * sum

    cmpq   $0, %r9
    jne    .Lstep2_outer
.Lskip2:

    # ============================================================
    # STEP 3: x[i] += z[i]
    # ============================================================
    testq  %r12, %r12
    jz     .Lskip3

    # Vector part: 8 at a time
    movq   %r12, %rdx
    shrq   $3, %rdx
    salq   $3, %rdx              # rdx = (n/8)*8
    movq   %rdx, %rbp
    shrq   $3, %rbp              # iterations
    xorq   %rdi, %rdi            # element offset
    leaq   (%rbx), %rsi          # rsi = x
    leaq   (%r8), %r9            # r9 = z

.Lstep3_vec:
    vmovupd (%rsi, %rdi, 8), %ymm0
    vaddpd  (%r9, %rdi, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi, %rdi, 8)
    addq   $8, %rdi
    decq   %rbp
    jnz    .Lstep3_vec

    # Scalar remainder
    movq   %r12, %rbp
    subq   %rdx, %rbp
.Lstep3_rem:
    testq  %rbp, %rbp
    jz     .Lskip3
    addsd  (%r9, %rdi, 8), %xmm0
    addsd  %xmm0, (%rsi, %rdi, 8)
    addq   $8, %rdi
    decq   %rbp
    jnz    .Lstep3_rem
.Lskip3:

    # ============================================================
    # STEP 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    testq  %r12, %r12
    jz     .Lskip4

    movq   %r12, %r9
.Lstep4_outer:
    decq   %r9                   # r9 = i
    movq   %r9, %rax
    imulq  %r12, %rax           # rax = i * n
    leaq   (%r13, %rax, 8), %rsi  # rsi = &A[i][0]

    xorpd  %xmm0, %xmm0
    xorpd  %xmm1, %xmm1
    xorpd  %xmm2, %xmm2
    xorpd  %xmm3, %xmm3

    # Vector part: 8 doubles per iteration
    movq   %r12, %rax
    shrq   $3, %rax
    salq   $3, %rax              # rax = (n/8)*8
    movq   %rax, %rbp
    shrq   $3, %rbp              # iterations
    xorq   %rdi, %rdi            # element offset

.Lstep4_vec:
    movupd (%rsi, %rdi, 8), %xmm4
    mulpd  (%rbx, %rdi, 8), %xmm4
    addpd  %xmm4, %xmm0
    movupd 32(%rsi, %rdi, 8), %xmm5
    mulpd  32(%rbx, %rdi, 8), %xmm5
    addpd  %xmm5, %xmm1
    movupd 64(%rsi, %rdi, 8), %xmm6
    mulpd  64(%rbx, %rdi, 8), %xmm6
    addpd  %xmm6, %xmm2
    movupd 96(%rsi, %rdi, 8), %xmm7
    mulpd  96(%rbx, %rdi, 8), %xmm7
    addpd  %xmm7, %xmm3
    addq   $8, %rdi
    decq   %rbp
    jnz    .Lstep4_vec

    # Scalar remainder
    movq   %r12, %rbp
    subq   %rax, %rbp            # rbp = n - (n/8)*8
.Lstep4_rem:
    testq  %rbp, %rbp
    jz     .Lstep4_rem_done
    movsd  (%rsi, %rdi, 8), %xmm4
    mulsd  (%rbx, %rdi, 8), %xmm4
    addsd  %xmm4, %xmm0
    addq   $8, %rdi
    decq   %rbp
    jnz    .Lstep4_rem
.Lstep4_rem_done:

    # Horizontal sum of 4 accumulators
    addpd  %xmm1, %xmm0
    addpd  %xmm3, %xmm2
    addpd  %xmm2, %xmm0
    # xmm0 = [s0+s2, s1+s3]
    movsd  %xmm0, %xmm1
    psrldq $8, %xmm1
    addsd  %xmm1, %xmm0
    # xmm0 low 64 bits = total sum

    mulsd  (%rsp), %xmm0         # * alpha
    addsd  %xmm0, (%r11, %r9, 8)  # w[i] += alpha * sum

    cmpq   $0, %r9
    jne    .Lstep4_outer
.Lskip4:

    # Epilogue
    addq   $40, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

.section .note.GNU-stack,"",@progbits
