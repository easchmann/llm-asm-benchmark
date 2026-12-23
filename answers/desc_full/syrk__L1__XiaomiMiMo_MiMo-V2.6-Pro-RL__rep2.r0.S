    .text
    .globl  syrk
    .type   syrk, @function
    .align  16

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# C[i*n + j] = beta * C[i*n + j] + alpha * sum_k A[i*m + k] * A[j*m + k]
# only updates j <= i (lower triangle + diagonal).
#
# Register usage (steady state):
#   r12 = n                     r13 = m
#   rbx = m >> 3   (8-wide vector iterations)
#   rbp = pointer to first row of A        (A base)
#   r15 = pointer to row i of A            r14 = pointer to row i of C
#   r10 = pointer to row j of A            rdx = pointer to C[i][j]
#   rcx = i                                r8  = j
#   rdi, rsi, r11, rax = scratch used inside the dot product
#   xmm13 = alpha, xmm14 = beta
#   ymm8/ymm9 = vector accumulators, xmm12 = 2-wide tail accumulator

syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = m
    movq    %rdx, %r14              # r14 = C row pointer (initially row 0)
    movq    %rcx, %rbp              # rbp = A base
    movq    %rcx, %r15              # r15 = A row-i pointer (initially row 0)
    vmovsd  %xmm0, %xmm13           # alpha
    vmovsd  %xmm1, %xmm14           # beta

    movq    %r13, %rbx
    shrq    $3, %rbx                # rbx = m >> 3

    xorl    %ecx, %ecx              # i = 0

.Li_loop:
    cmpq    %r12, %rcx              # i >= n  ->  done
    jge     .Ldone

    movq    %r14, %rdx              # rdx = &C[i][0]
    movq    %rbp, %r10              # r10 = row 0 of A
    xorl    %r8d, %r8d              # j = 0

.Lj_loop:
    cmpq    %rcx, %r8               # j > i  ->  next row of C
    ja      .Lnext_i

    # ----------- dot product: sum_k A[i][k] * A[j][k] -----------
    vpxor   %ymm8, %ymm8, %ymm8     # acc0
    vpxor   %ymm9, %ymm9, %ymm9     # acc1
    vpxor   %xmm12, %xmm12, %xmm12  # 2-wide tail accumulator

    movq    %r15, %rdi              # rdi = cursor over row i of A
    movq    %r10, %rsi              # rsi = cursor over row j of A
    movq    %rbx, %r11              # r11 = m >> 3
    testq   %r11, %r11
    jz      .Lk_done

.Lk8:                               # consume 8 doubles (2 x 4-wide) per iteration
    vmovupd (%rdi), %ymm0
    vmovupd 32(%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm1, %ymm9, %ymm9
    addq    $64, %rdi
    addq    $64, %rsi
    decq    %r11
    jnz     .Lk8

.Lk_done:
    # tail: rdi/rsi now point to the m & 7 leftover elements
    movq    %r13, %r11
    andq    $7, %r11                # remaining count
    cmpq    $4, %r11
    jb      .Ltail2
    vmovupd (%rdi), %ymm0           # 4 doubles
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %r11
.Ltail2:
    cmpq    $2, %r11
    jb      .Ltail1
    vmovupd (%rdi), %xmm0           # 2 doubles
    vmovupd (%rsi), %xmm2
    vmulpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm12, %xmm12
    addq    $16, %rdi
    addq    $16, %rsi
    subq    $2, %r11
.Ltail1:
    testq   %r11, %r11
    jz      .Lsum
    vmovsd  (%rdi), %xmm0           # 1 double
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm12, %xmm12

.Lsum:                              # horizontal reduction -> sum in xmm9[0]
    vaddpd      %ymm9, %ymm8, %ymm8
    vextractf128 $1, %ymm8, %xmm9
    vaddpd      %xmm9, %xmm8, %xmm8
    vaddpd      %xmm12, %xmm8, %xmm8
    vunpckhpd   %xmm8, %xmm8, %xmm9     # xmm9[0] = xmm8[1]
    vaddsd      %xmm8, %xmm9, %xmm9     # xmm9[0] = dot product

    # C[i][j] = beta * C[i][j] + alpha * sum
    vmulsd  (%rdx), %xmm14, %xmm2       # beta * C[i][j]
    vmulsd  %xmm9, %xmm13, %xmm3        # alpha * sum
    vaddsd  %xmm3, %xmm2, %xmm4
    vmovsd  %xmm4, (%rdx)

    # next j
    addq    $8, %rdx                    # next C element of row i
    leaq    (%r10,%r13,8), %r10         # next row of A
    incq    %r8
    jmp     .Lj_loop

.Lnext_i:
    incq    %rcx                        # i++
    leaq    (%r14,%r12,8), %r14         # C row pointer += n * 8
    leaq    (%r15,%r13,8), %r15         # A row pointer += m * 8
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
