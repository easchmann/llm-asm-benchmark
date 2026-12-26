.code64
.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V ABI:
#   rdi=n, xmm0=alpha, xmm1=beta, rdx=A, rcx=u1, r8=v1, r9=u2
#   [rsp+8]=v2, [rsp+16]=w, [rsp+24]=x, [rsp+32]=y, [rsp+40]=z

gemver:
    pushq  %r15
    pushq  %r14
    pushq  %r13
    pushq  %r12
    pushq  %rbx
    pushq  %rbp
    subq   $32, %rsp

    # Save alpha and beta
    movsd  %xmm0, 0(%rsp)
    movsd  %xmm1, 8(%rsp)

    # r12 = n
    movq   %rdi, %r12
    # r13 = A
    movq   %rdx, %r13
    # r14 = u1
    movq   %rcx, %r14
    # r15 = v1
    movq   %r8,  %r15
    # rbx = u2
    movq   %r9,  %rbx
    # rbp = v2
    movq   88(%rsp),   %rbp
    # r11 = w
    movq   96(%rsp),   %r11
    # rdi = x
    movq   104(%rsp),  %rdi
    # r8 = y
    movq   112(%rsp),  %r8
    # r9 = z
    movq   120(%rsp),  %r9

    # xmm6 = alpha
    movsd  0(%rsp), %xmm6
    # xmm7 = beta
    movsd  8(%rsp), %xmm7

    # ============================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq   %r10, %r10
.p1_outer:
    cmpq   %r10, %r12
    jge    .phase2

    # Load scalars u1[i] and u2[i]
    vmovsd (%r14, %r10, 8), %xmm0
    vmovsd (%rbx, %r10, 8), %xmm1

    # Compute row start of A: &A[i*n]
    movq   %r10, %rax
    imulq  %r12, %rax
    leaq   (%r13, %rax, 8), %rcx

    # Vectorized inner loop over j
    movq   %r15, %rdx       # v1 pointer
    movq   %rbp, %rsi       # v2 pointer
    movq   %r12, %rax
    shrq   $3, %rax         # n/8 iterations

.p1_vec:
    testq  %rax, %rax
    je     .p1_scalar
    # Broadcast u1[i] to ymm2
    vmovddup %xmm0, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    # Broadcast u2[i] to ymm3
    vmovddup %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    # ymm4 = u1[i] * v1[j..j+7]
    vmovupd (%rdx), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    # ymm5 = u2[i] * v2[j..j+7]
    vmovupd (%rsi), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    # ymm4 = A[i][j..j+7] + ymm4 + ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd (%rcx), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    addq   $64, %rcx
    addq   $64, %rdx
    addq   $64, %rsi
    decq   %rax
    jne    .p1_vec
    jmp    .p1_done

.p1_scalar:
    movq   %r12, %rax
    andq   $7, %rax
.p1_scalar_loop:
    testq  %rax, %rax
    je     .p1_done
    vmovsd (%rdx), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd (%rsi), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd (%rcx), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)
    addq   $8, %rcx
    addq   $8, %rdx
    addq   $8, %rsi
    decq   %rax
    jne    .p1_scalar_loop

.p1_done:
    incq   %r10
    jmp    .p1_outer

    # ============================================================
    # Phase 2: x[col] += beta * sum_j A[j][col] * y[j]
    # ============================================================
.phase2:
    # Process 8 columns at a time
    xorq   %r10, %r10
.p2_group:
    # Check if we have at least 8 columns remaining
    movq   %r12, %rax
    subq   %r10, %rax
    cmpq   $8, %rax
    jb     .p2_tail

    # Vectorized: process columns [r10, r10+8)
    vpxor  %ymm0, %ymm0, %ymm0       # accumulator
    leaq   (%r13, %r10, 8), %rcx     # start of row 0, at column r10
    movq   %r12, %rdx
    salq   $3, %rdx                   # row stride in bytes = n*8
    xorq   %rax, %rax                 # row counter

.p2_inner:
    cmpq   %rax, %r12
    jge    .p2_store
    # Broadcast y[j] to ymm2
    vmovsd (%r8, %rax, 8), %xmm1
    vmovddup %xmm1, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    # acc += A[j][col..col+7] * y[j]
    vmovupd (%rcx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq   %rdx, %rcx
    incq   %rax
    jmp    .p2_inner

.p2_store:
    # x[col..col+7] += beta * acc
    vmovddup %xmm7, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdi, %r10, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi, %r10, 8)
    addq   $8, %r10
    jmp    .p2_group

.p2_tail:
    # Scalar: process remaining columns one at a time
    movq   %r10, %rax
.p2_tail_col:
    cmpq   %rax, %r12
    jge    .phase3
    xorpd  %xmm0, %xmm0
    xorq   %rcx, %rcx
.p2_tail_inner:
    cmpq   %rcx, %r12
    jge    .p2_tail_store
    # A[rcx][rax] = A[rcx * n + rax]
    movq   %rcx, %rdx
    imulq  %r12, %rdx
    addq   %rax, %rdx
    salq   $3, %rdx
    addq   %r13, %rdx
    vmovsd (%r8, %rcx, 8), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq   %rcx
    jmp    .p2_tail_inner

.p2_tail_store:
    vmulsd %xmm7, %xmm0, %xmm0
    vaddsd (%rdi, %rax, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi, %rax, 8)
    incq   %rax
    jmp    .p2_tail_col

    # ============================================================
    # Phase 3: x[i] += z[i]
    # ============================================================
.phase3:
    movq   %r12, %rax
    shrq   $3, %rax
    xorq   %rcx, %rcx
.p3_vec:
    testq  %rax, %rax
    je     .p3_scalar
    vmovupd (%r9, %rcx), %ymm0
    vaddpd (%rdi, %rcx), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %rcx)
    addq   $64, %rcx
    decq   %rax
    jne    .p3_vec

.p3_scalar:
    movq   %r12, %rax
    andq   $7, %rax
.p3_scalar_loop:
    testq  %rax, %rax
    je     .phase4
    vmovsd (%r9, %rcx), %xmm0
    vaddsd (%rdi, %rcx), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi, %rcx)
    addq   $8, %rcx
    decq   %rax
    jne    .p3_scalar_loop

    # ============================================================
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
.phase4:
    xorq   %r10, %r10
.p4_outer:
    cmpq   %r10, %r12
    jge    .epilogue
    # Row start of A: &A[i*n]
    movq   %r10, %rax
    imulq  %r12, %rax
    leaq   (%r13, %rax, 8), %rcx
    # Accumulators
    vpxor  %ymm0, %ymm0, %ymm0
    xorpd  %xmm1, %xmm1
    # Vectorized dot product
    movq   %r12, %rax
    shrq   $3, %rax
    xorq   %rdx, %rdx
.p4_inner:
    testq  %rax, %rax
    je     .p4_tail
    vmovupd (%rcx, %rdx), %ymm2
    vmovupd (%rdi, %rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq   $64, %rdx
    decq   %rax
    jne    .p4_inner

.p4_tail:
    movq   %r12, %rax
    andq   $7, %rax
.p4_tail_loop:
    testq  %rax, %rax
    je     .p4_reduce
    vmovsd (%rcx, %rdx), %xmm2
    vmovsd (%rdi, %rdx), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq   $8, %rdx
    decq   %rax
    jne    .p4_tail_loop

.p4_reduce:
    # Reduce ymm0 [d0,d1,d2,d3] + xmm1 [d4,d5,d6,d7] to scalar
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm2       # xmm2 = [d0+d2, d1+d3]
    vextractfd $1, %xmm2, %xmm3      # xmm3 = [d1+d3, 0, 0, 0]
    vaddsd %xmm3, %xmm2, %xmm2       # xmm2 = [d0+d1+d2+d3, ...]
    vaddsd %xmm1, %xmm2, %xmm2       # xmm2 = [total, ...]
    # w[i] += alpha * total
    vmulsd %xmm6, %xmm2, %xmm2
    vaddsd (%r11, %r10, 8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11, %r10, 8)
    incq   %r10
    jmp    .p4_outer

.epilogue:
    vzeroupper
    addq   $32, %rsp
    popq   %rbp
    popq   %rbx
    popq   %r12
    popq   %r13
    popq   %r14
    popq   %r15
    ret

.size gemver, .-gemver
