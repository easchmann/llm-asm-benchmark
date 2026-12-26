# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C[i][j] <- beta * C[i][j] + alpha * sum_k A[i][k]*A[j][k],  for 0 <= j <= i < n
#
# C: n x n row-major (only lower triangle incl. diagonal is written)
# A: n x m row-major
#
# System V AMD64: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp            # (%rsp): spills (alpha)

    # load arguments into stable registers
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = m
    mov %rdx, %r14           # r14 = C
    mov %rcx, %r15           # r15 = A

    vmovsd %xmm0, (%rsp)     # save alpha
    vbroadcastsd (%rsp), %ymm15   # ymm15 = alpha broadcast (low lane usable as scalar)
    vmovapd %xmm1, %xmm14    # xmm14 = beta (scalar)

    xor %ebx, %ebx           # i = 0
.Li_loop:
    cmp %r12, %rbx           # i < n ?
    jge .Ldone

    # rbp = &A[i][0] = A + i*m
    mov %r13, %rax
    imul %rbx, %rax
    lea (%r15,%rax,8), %rbp

    # rdi = &C[i][0] = C + i*n   (row pointer of C, advanced per j)
    mov %r12, %rax
    imul %rbx, %rax
    lea (%r14,%rax,8), %rdi

    xor %r8d, %r8d           # j = 0
.Lj_loop:
    cmp %rbx, %r8            # j <= i ?
    jg .Lj_done

    # r9 = &A[j][0] = A + j*m
    mov %r13, %rax
    imul %r8, %rax
    lea (%r15,%rax,8), %r9

    # dot = sum_k A[i][k]*A[j][k]
    vxorpd %ymm0, %ymm0, %ymm0    # vector accumulator
    vxorpd %xmm3, %xmm3, %xmm3    # scalar accumulator for tail elements
    xor %eax, %eax                # k = 0

.Lk_vec:
    lea 4(%rax), %r10
    cmp %r13, %r10
    jg .Lk_tail                   # fewer than 4 elements left
    vmovupd (%rbp,%rax,8), %ymm1  # A[i][k..k+3]
    vmovupd (%r9,%rax,8), %ymm2   # A[j][k..k+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # acc += a * b
    add $4, %rax
    jmp .Lk_vec

.Lk_tail:
    cmp %r13, %rax                # k < m ?
    jge .Lk_end
    vmovsd (%rbp,%rax,8), %xmm1   # A[i][k]
    vmulsd (%r9,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3    # tail_acc += product
    inc %rax
    jmp .Lk_tail

.Lk_end:
    # horizontal sum of the 128/256-bit accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0    # lane0 = s0+s2, lane1 = s1+s3
    vaddsd %xmm3, %xmm0, %xmm0    # add scalar-tail part (lane1 preserved)
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 low lane = full dot product

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd (%rdi), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1   # beta * C[i][j]
    vfmadd231sd %xmm15, %xmm0, %xmm1   # += alpha * dot
    vmovsd %xmm1, (%rdi)

    add $8, %rdi                  # next column in row i of C
    inc %r8
    jmp .Lj_loop

.Lj_done:
    inc %rbx                      # next row
    jmp .Li_loop

.Ldone:
    vzeroupper
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size syrk, .-syrk

.section .note.GNU-stack,"",@progbits
