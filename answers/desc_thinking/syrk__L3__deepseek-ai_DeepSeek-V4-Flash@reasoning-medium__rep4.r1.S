    .section .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
# C and A are row-major.
# Updates lower triangle of C:
#   C[i][j] = alpha * (A[i][:] . A[j][:]) + beta * C[i][j]   for j <= i.

syrk:
    # Save callee-saved integer registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save callee-saved XMM registers (xmm8, xmm9)
    subq $16, %rsp
    movsd %xmm8, 0(%rsp)
    movsd %xmm9, 8(%rsp)

    # Preserve arguments in callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # m
    movq %rdx, %r14          # C
    movq %rcx, %r15          # A
    movsd %xmm0, %xmm8       # alpha
    movsd %xmm1, %xmm9       # beta

    # i = 0
    xorl %ebx, %ebx

.Li_loop:
    cmpq %r12, %rbx
    jge .Lend_i

    # r10 = &A[i][0] = A + i * m
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r10

    # j = 0
    xorl %r11d, %r11d

.Lj_loop:
    cmpq %rbx, %r11
    jg .Lend_j

    # rdx = &A[j][0] = A + j * m
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rdx

    # ---- Compute dot product: sum = A[i][k] * A[j][k] for k=0..m-1 ----
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator = 0.0

    # Use vector path if m >= 4
    cmpq $4, %r13
    jl .Lscalar_only

    # Vector loop, 4 doubles at a time
    movq %r13, %rsi
    subq $4, %rsi                  # rsi = m - 4
    xorl %ecx, %ecx                # k = 0

.Lvector_loop:
    vmovupd (%r10,%rcx,8), %ymm1   # A[i][k..k+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # A[j][k..k+3]
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %rcx
    cmpq %rsi, %rcx
    jle .Lvector_loop

    # Reduce ymm0 to a single double in xmm0
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    jmp .Lscalar_remainder_start

.Lscalar_only:
    xorl %ecx, %ecx

.Lscalar_remainder_start:
    cmpq %r13, %rcx
    jge .Ldot_done

.Lscalar_loop:
    movsd (%r10,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %r13, %rcx
    jl .Lscalar_loop

.Ldot_done:
    # xmm0 = alpha * dot
    mulsd %xmm8, %xmm0

    # rsi = &C[i][j] = C + (i * n + j) * 8
    movq %rbx, %rax
    imulq %r12, %rax
    addq %r11, %rax
    leaq (%r14,%rax,8), %rsi

    # xmm1 = beta * C[i][j], add and store
    movsd (%rsi), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)

    incq %r11
    jmp .Lj_loop

.Lend_j:
    incq %rbx
    jmp .Li_loop

.Lend_i:
    # Restore xmm8 and xmm9
    movsd 8(%rsp), %xmm9
    movsd 0(%rsp), %xmm8
    addq $16, %rsp

    # Restore integer registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    vzeroupper
    ret

.size syrk, .-syrk
