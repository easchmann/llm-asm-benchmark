# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Args (System V AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# C is n x n row-major, A is n x m row-major.
# For i in [0,n), for j in [0,i] (lower triangle incl diagonal):
#   C[i*n+j] = alpha * dot(A[i,:], A[j,:]) + beta * C[i*n+j]

    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Save args we need across calls
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
    movq %rdi, %r8          # r8 = n
    movq %rsi, %r9          # r9 = m
    movq %rdx, %r10         # r10 = C
    movq %rcx, %r11         # r11 = A

    testq %r8, %r8
    jle .Ldone
    testq %r9, %r9
    jle .Ldone

    # broadcast alpha and beta into xmm registers for use throughout
    movsd %xmm0, -8(%rsp)   # not safe below red zone usage pattern; use proper stack
    # We'll instead keep alpha/beta in dedicated xmm regs that we don't clobber:
    # xmm14 = alpha (broadcast), xmm15 = beta (broadcast)
    movddup %xmm0, %xmm14
    movddup %xmm1, %xmm15

    # r12 = i (row index), loop 0..n-1
    xorq %r12, %r12
.Louter_i:
    cmpq %r8, %r12
    jge .Ldone

    # row A[i] pointer: r13 = A + i*m*8
    movq %r12, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r13   # r13 = A_row_i

    # row C[i] pointer base: C + i*n*8
    movq %r12, %rax
    imulq %r8, %rax
    leaq (%r10,%rax,8), %rbp   # rbp = C_row_i

    xorq %rbx, %rbx            # rbx = j, loop 0..i
.Linner_j:
    cmpq %r12, %rbx
    jg .Lend_inner_j

    # row A[j] pointer: r14 = A + j*m*8
    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r14   # r14 = A_row_j

    # compute dot(A_row_i, A_row_j) over m elements
    # use vector accumulation with AVX (ymm) 4 doubles at a time, fallback scalar tail
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator (4 lanes)
    xorq %r15, %r15             # r15 = k index

    movq %r9, %rax
    andq $-4, %rax               # rax = m rounded down to multiple of 4
    cmpq $0, %rax
    je .Lktail_setup

.Lkloop4:
    cmpq %rax, %r15
    jge .Lktail_setup
    vmovupd (%r13,%r15,8), %ymm3
    vmovupd (%r14,%r15,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %r15
    jmp .Lkloop4

.Lktail_setup:
    # horizontal sum of ymm2 into scalar xmm2 (low 64 bits)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2 = [a0+a2, a1+a3]
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] = sum of all 4

.Lktail_loop:
    cmpq %r9, %r15
    jge .Lkdone
    vmovsd (%r13,%r15,8), %xmm3
    vmovsd (%r14,%r15,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %r15
    jmp .Lktail_loop

.Lkdone:
    vzeroupper
    # xmm2 (low) = dot product
    # result = alpha*dot + beta*C[i*n+j]
    movq %rbx, %rax
    # pointer to C[i][j]
    leaq (%rbp,%rax,8), %rax    # rax = &C[i*n + j]

    vmulsd %xmm14, %xmm2, %xmm2     # xmm2 = alpha * dot
    vmovsd (%rax), %xmm3
    vmulsd %xmm15, %xmm3, %xmm3     # xmm3 = beta * C[i][j]
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rax)

    incq %rbx
    jmp .Linner_j

.Lend_inner_j:
    incq %r12
    jmp .Louter_i

.Ldone:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
