.file "gemver.S"
.text
.globl gemver
.type gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
# Registers on entry:
#   %rdi = n
#   %rsi = alpha
#   %rdx = beta
#   %rcx = A
#   %r8  = u1
#   %r9  = v1
# Stack: u2, v2, w, x, y, z at 8(%rsp)..48(%rsp)
gemver:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rcx, %r13          # A
    movq %r8, %r14           # u1
    movq %r9, %r15           # v1

    # Load stack arguments
    movq 48(%rsp), %r8       # u2
    movq 56(%rsp), %r9       # v2
    movq 64(%rsp), %r10      # w
    movq 72(%rsp), %r11      # x
    movq 80(%rsp), %r12      # y
    movq 88(%rsp), %rbx      # z

    # Move scalar arguments to XMM registers
    movsd %xmm0, %xmm13      # alpha
    movsd %xmm1, %xmm14      # beta

    testq %rbp, %rbp
    jle .Lend

    # ------------------------------------------------------------
    # Kernel 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Vectorized over j (inner loop) with AVX2 (4 doubles per iter)
    # ------------------------------------------------------------
    xorq %rax, %rax          # i = 0
.Louter_i1:
    # Broadcast u1[i], u2[i]
    vmovsd (%r14,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0        # u1[i]
    vmovsd (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1        # u2[i]

    xorq %rcx, %rcx          # j = 0
.Linner_j1:
    # Load v1[j:j+3], v2[j:j+3]
    vmovupd (%r15,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3

    # u1[i]*v1 + u2[i]*v2
    vmulpd %ymm2, %ymm0, %ymm4
    vfmadd231pd %ymm3, %ymm1, %ymm4

    # Load A[i*n + j]
    vmovupd (%r13,%rax,8,%rcx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8,%rcx,8)

    addq $4, %rcx
    cmpq %rbp, %rcx
    jl .Linner_j1

    # Remainder loop for j
    cmpq %rbp, %rcx
    jge .Lnext_i1
.Lrem_j1:
    vmovsd (%r15,%rcx,8), %xmm2
    vmovsd (%r9,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm4
    vfmadd231sd %xmm3, %xmm1, %xmm4
    vmovsd (%r13,%rax,8,%rcx,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8,%rcx,8)
    incq %rcx
    cmpq %rbp, %rcx
    jl .Lrem_j1

.Lnext_i1:
    incq %rax
    cmpq %rbp, %rax
    jl .Louter_i1

    # ------------------------------------------------------------
    # Kernel 2: x[i] += beta * sum_j A[j*n + i] * y[j]
    # We compute column-wise: iterate j outer, i inner vectorized
    # ------------------------------------------------------------
    xorq %rcx, %rcx          # j = 0
.Louter_j2:
    vmovsd (%r12,%rcx,8), %xmm0    # y[j]
    vmulsd %xmm14, %xmm0, %xmm0    # beta * y[j]
    vbroadcastsd %xmm0, %ymm0

    xorq %rax, %rax          # i = 0
.Linner_i2:
    # Load A[j*n + i : i+3] (column elements, strided by n)
    # Use scalar loads + insert for strided access
    vmovsd (%r13,%rcx,8,%rax,8), %xmm1
    vmovsd 8(%r13,%rcx,8,%rax,8), %xmm2
    vmovsd 16(%r13,%rcx,8,%rax,8), %xmm3
    vmovsd 24(%r13,%rcx,8,%rax,8), %xmm4
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vinsertf128 $1, %xmm4, %ymm3, %ymm3
    vperm2f128 $0x20, %ymm3, %ymm1, %ymm2   # not correct; simpler: use 128-bit
    # Actually, just use 128-bit vector for 2 elements at a time
    vmovsd (%r13,%rcx,8,%rax,8), %xmm1
    vmovsd 8(%r13,%rcx,8,%rax,8), %xmm2
    vmovhpd %xmm2, %xmm1, %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovupd (%r11,%rax,8), %xmm2
    vaddpd %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r11,%rax,8)

    addq $2, %rax
    cmpq %rbp, %rax
    jl .Linner_i2

    # Remainder for i
    cmpq %rbp, %rax
    jge .Lnext_j2
.Lrem_i2:
    vmovsd (%r12,%rcx,8), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd (%r13,%rcx,8,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r11,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Lrem_i2

.Lnext_j2:
    incq %rcx
    cmpq %rbp, %rcx
    jl .Louter_j2

    # ------------------------------------------------------------
    # Kernel 3: x[i] += z[i]
    # ------------------------------------------------------------
    xorq %rax, %rax
.Lloop3:
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%rbx,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    cmpq %rbp, %rax
    jl .Lloop3
    # remainder
    cmpq %rbp, %rax
    jge .Lkernel4
.Lrem3:
    vmovsd (%r11,%rax,8), %xmm0
    vmovsd (%rbx,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Lrem3

    # ------------------------------------------------------------
    # Kernel 4: w[i] += alpha * sum_j A[i*n + j] * x[j]
    # i outer, j inner vectorized (row access contiguous)
    # ------------------------------------------------------------
.Lkernel4:
    xorq %rax, %rax          # i = 0
.Louter_i4:
    vxorpd %ymm0, %ymm0, %ymm0    # accumulator
    xorq %rcx, %rcx          # j = 0
.Linner_j4:
    vmovupd (%r13,%rax,8,%rcx,8), %ymm1   # A[i*n + j]
    vmovupd (%r11,%rcx,8), %ymm2          # x[j]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    cmpq %rbp, %rcx
    jl .Linner_j4
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm1
    vmulsd %xmm13, %xmm1, %xmm1    # * alpha
    vmovsd (%r10,%rax,8), %xmm0    # w[i]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)

    # Remainder j
    cmpq %rbp, %rcx
    jge .Lnext_i4
.Lrem_j4:
    vmovsd (%r13,%rax,8,%rcx,8), %xmm1
    vmovsd (%r11,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    cmpq %rbp, %rcx
    jl .Lrem_j4
    # finalize remainder
    vmulsd %xmm13, %xmm0, %xmm0
    vmovsd (%r10,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rax,8)

.Lnext_i4:
    incq %rax
    cmpq %rbp, %rax
    jl .Louter_i4

.Lend:
    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
