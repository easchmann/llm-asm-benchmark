    .text
    .globl  syrk
    .type   syrk, @function
# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (,%rdi,8), %r13         # r13 = C row stride (8*n)
    leaq    (,%rsi,8), %r14         # r14 = A row stride (8*m)
    movq    %rsi, %r15
    andq    $-4, %r15               # r15 = m4 = m & ~3 (vector bound)

    xorl    %r8d, %r8d              # i = 0
    movq    %rcx, %r11              # Ai = A (row i of A)
    movq    %rdx, %r12              # Ci = C (row i of C)

.Louter:
    xorl    %r9d, %r9d              # j = 0
    movq    %rcx, %rbx              # Aj = A (row j of A)

.Linner:
    vxorpd  %ymm2, %ymm2, %ymm2     # dot-product accumulator = 0
    xorl    %r10d, %r10d            # k = 0

# vector k-loop: 4 doubles per iteration, k in [0, m4)
.Lkvec:
    cmpq    %r15, %r10
    jge     .Lkvec_done
    vmovupd (%r11,%r10,8), %ymm3    # A[i][k..k+3]
    vmovupd (%rbx,%r10,8), %ymm4    # A[j][k..k+3]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %r10
    jmp     .Lkvec
.Lkvec_done:

# horizontal reduction of ymm2 -> scalar in low lane of xmm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2     # two partial sums
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # one scalar sum in xmm2[63:0]

# scalar k-tail: k in [m4, m)
.Lkscalar:
    cmpq    %rsi, %r10
    jge     .Lkscalar_done
    vmovsd  (%r11,%r10,8), %xmm3    # A[i][k]
    vmulsd  (%rbx,%r10,8), %xmm3, %xmm3   # * A[j][k]
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $1, %r10
    jmp     .Lkscalar
.Lkscalar_done:

# C[i][j] = alpha * sum + beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2             # alpha * sum
    vmovsd  (%r12,%r9,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5             # beta * C[i][j]
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r9,8)

    addq    $1, %r9                 # j++
    addq    %r14, %rbx              # Aj += 8*m
    cmpq    %r8, %r9
    jle     .Linner                 # loop while j <= i

    addq    $1, %r8                 # i++
    addq    %r14, %r11              # Ai += 8*m
    addq    %r13, %r12              # Ci += 8*n
    cmpq    %rdi, %r8
    jl      .Louter                 # loop while i < n

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
