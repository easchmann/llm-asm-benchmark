# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Args (SysV):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# for i in 0..n-1:
#   for j in 0..i:
#     C[i*n+j] = beta*C[i*n+j] + alpha * sum_{k=0}^{m-1} A[i*m+k]*A[j*m+k]

.globl syrk
.type syrk,@function

syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Save args into stable registers
    movq %rdi, %r8        # n
    movq %rsi, %r9         # m
    movq %rdx, %r10        # C
    movq %rcx, %r11        # A

    # keep alpha in xmm0, beta in xmm1 for whole function (callee-saved not needed, but we won't call anything)
    # broadcast alpha to xmm2, beta stays in xmm1
    movaps %xmm0, %xmm15    # alpha broadcast scalar kept
    movaps %xmm1, %xmm14    # beta scalar kept

    xorq %rbx, %rbx        # i = 0
.Louter:
    cmpq %r8, %rbx
    jge .Ldone

    # row A_i base = A + i*m*8
    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r12   # r12 = &A[i*m]

    # C row base = C + i*n*8
    movq %rbx, %rax
    imulq %r8, %rax
    leaq (%r10,%rax,8), %r13   # r13 = &C[i*n]

    xorq %r14, %r14   # j = 0
.Linner:
    cmpq %rbx, %r14
    jg .Lnextrow        # j > i -> done with this row

    # row A_j base = A + j*m*8
    movq %r14, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r15   # r15 = &A[j*m]

    # compute dot product sum over k=0..m-1 of A_i[k]*A_j[k]
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator (4 doubles)
    xorq %rcx, %rcx             # k = 0
    movq %r9, %rdx
    andq $-4, %rdx               # m rounded down to multiple of 4

.Lvec_loop:
    cmpq %rdx, %rcx
    jge .Lvec_done
    vmovupd (%r12,%rcx,8), %ymm3
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    addq $4, %rcx
    jmp .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm2 into xmm5 (scalar double)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2     # xmm2 low 2 doubles = partial sums
    vhaddpd %xmm2, %xmm2, %xmm5    # xmm5[0] = sum of the 2 doubles

    # scalar tail loop
.Lscalar_loop:
    cmpq %r9, %rcx
    jge .Lscalar_done
    vmovsd (%r12,%rcx,8), %xmm3
    vmovsd (%r15,%rcx,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    incq %rcx
    jmp .Lscalar_loop

.Lscalar_done:
    # xmm5 = dot product
    # result = alpha*dot + beta*C[i][j]
    vmulsd %xmm15, %xmm5, %xmm5      # xmm5 = alpha * dot
    vmovsd (%r13,%r14,8), %xmm6      # old C[i][j]
    vmulsd %xmm14, %xmm6, %xmm6      # beta * C[i][j]
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%r14,8)

    incq %r14
    jmp .Linner

.Lnextrow:
    incq %rbx
    jmp .Louter

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size syrk,.-syrk
