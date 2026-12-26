# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# for i in 0..n-1:
#   for j in 0..i:
#     C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]

    .globl syrk
    .text
    .type syrk,@function

syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Save args into stable registers
    movq %rdi, %r8      # n
    movq %rsi, %r9       # m
    movq %rdx, %r10      # C
    movq %rcx, %r11      # A
    movsd %xmm0, 8(%rsp) # placeholder not used; we'll keep alpha/beta in xmm regs across calls (no calls made)
    # alpha stays in xmm0, beta stays in xmm1 throughout - no function calls happen.

    xorq %r12, %r12      # i = 0

.i_loop:
    cmpq %r8, %r12
    jge .done

    # row_i_A = A + i*m*8
    movq %r12, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r13   # r13 = pointer to A[i][0]

    # row_i_C = C + i*n*8
    movq %r12, %rax
    imulq %r8, %rax
    leaq (%r10,%rax,8), %r14   # r14 = pointer to C[i][0]

    xorq %r15, %r15    # j = 0

.j_loop:
    cmpq %r12, %r15
    jg .j_done          # j > i -> done with this row

    # row_j_A = A + j*m*8
    movq %r15, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %rbp   # rbp = pointer to A[j][0]

    # compute dot product sum_k A[i][k]*A[j][k], k=0..m-1
    xorq %rbx, %rbx    # k = 0
    vxorpd %xmm2, %xmm2, %xmm2   # accumulator vector (4 doubles)
    vxorpd %xmm3, %xmm3, %xmm3   # second accumulator for unrolling safety

    movq %r9, %rcx
    andq $-4, %rcx     # rcx = m rounded down to multiple of 4

.k_loop_vec:
    cmpq %rcx, %rbx
    jge .k_loop_vec_done

    vmovupd (%r13,%rbx,8), %xmm4
    vmovupd (%rbp,%rbx,8), %xmm5
    vmulpd %xmm4, %xmm5, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2

    vmovupd 16(%r13,%rbx,8), %xmm6
    vmovupd 16(%rbp,%rbx,8), %xmm7
    vmulpd %xmm6, %xmm7, %xmm6
    vaddpd %xmm6, %xmm3, %xmm3

    addq $4, %rbx
    jmp .k_loop_vec

.k_loop_vec_done:
    vaddpd %xmm3, %xmm2, %xmm2
    # horizontal sum of xmm2 (2 doubles)
    vhaddpd %xmm2, %xmm2, %xmm2
    # xmm2 low = sum of the two lanes

.k_loop_scalar:
    cmpq %r9, %rbx
    jge .k_loop_scalar_done

    vmovsd (%r13,%rbx,8), %xmm4
    vmovsd (%rbp,%rbx,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    incq %rbx
    jmp .k_loop_scalar

.k_loop_scalar_done:
    # xmm2 now holds the dot product sum (in low double)
    # result = beta * C[i][j] + alpha * sum
    vmovsd (%r14,%r15,8), %xmm6   # C[i][j]
    vmulsd %xmm1, %xmm6, %xmm6    # beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2    # alpha * sum
    vaddsd %xmm2, %xmm6, %xmm6
    vmovsd %xmm6, (%r14,%r15,8)

    incq %r15
    jmp .j_loop

.j_done:
    incq %r12
    jmp .i_loop

.done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size syrk, .-syrk
