.text
.globl gemver

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V x86-64 calling convention:
# rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
# xmm0 = alpha, xmm1 = beta
# stack: w, x, y, z (at 8,16,24,32(%rsp) on entry)

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # After 7 pushes, original stack args are at:
    # w: 56(%rsp), x: 64(%rsp), y: 72(%rsp), z: 80(%rsp)
    # Save v1, v2, alpha, beta to stack
    movq    %rcx, 24(%rsp)         # v1
    movq    %r9,  32(%rsp)         # v2
    movsd   %xmm0, 40(%rsp)        # alpha
    movsd   %xmm1, 48(%rsp)        # beta

    # Load all pointers/values into callee-saved regs
    movq    %rdi, %r13             # r13 = n
    movq    %rsi, %r14             # r14 = A
    movq    %rdx, %r15             # r15 = u1
    movq    24(%rsp), %rbx         # rbx = v1
    movq    32(%rsp), %r12         # r12 = v2
    movq    %r8,  %r10             # r10 = u2
    movq    56(%rsp), %r11         # r11 = w
    movq    64(%rsp), %r8          # r8 = x
    movq    72(%rsp), %r9          # r9 = y
    movq    80(%rsp), %rcx         # rcx = z

    # Precompute n & ~3 and save to stack
    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, 88(%rsp)

    # ==========================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==========================================================
    movq    $0, %rdx               # i = 0
.s1_outer:
    cmpq    %r13, %rdx
    jge     .s2_start

    # Compute row base: &A[i*n]
    movq    %rdx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r14, %rax             # rax = &A[i*n]

    # Load and broadcast u1[i], u2[i]
    movsd   (%r15, %rdx, 8), %xmm0
    vpbroadcastq %xmm0, %ymm0      # ymm0 = u1[i]
    movsd   (%r10, %rdx, 8), %xmm1
    vpbroadcastq %xmm1, %ymm1      # ymm1 = u2[i]

    # Vector loop over columns (steps of 4)
    movq    88(%rsp), %rcx         # rcx = n & ~3
    movq    $0, %rsi               # rsi = j (offset in bytes)
.s1_vec:
    cmpq    %rcx, %rsi
    jge     .s1_scalar

    leaq    (%rax, %rsi), %rdi     # rdi = &A[i*n + j]
    vmovupd (%rdi), %ymm2          # A[i*n+j .. j+3]
    vmovupd (%rbx, %rsi, 8), %ymm3 # v1[j..j+3]
    vmovupd (%r12, %rsi, 8), %ymm4 # v2[j..j+3]

    # Compute u1[i]*v1[j..j+3] + u2[i]*v2[j..j+3]
    vmulpd  %ymm0, %ymm3, %ymm5    # u1[i] * v1
    vmulpd  %ymm1, %ymm4, %ymm6    # u2[i] * v2
    vaddpd  %ymm5, %ymm6, %ymm7    # sum
    vaddpd  %ymm2, %ymm7, %ymm2    # A += sum
    vmovupd %ymm2, (%rdi)          # store back

    addq    $32, %rsi
    jmp     .s1_vec

.s1_scalar:
    # Scalar tail: j from (n & ~3) to n-1
    movq    88(%rsp), %rsi         # rsi = n & ~3
.s1_scalar_loop:
    cmpq    %r13, %rsi
    jge     .s1_next_row

    leaq    (%rax, %rsi, 8), %rdi  # rdi = &A[i*n + j]
    movsd   (%rbx, %rsi, 8), %xmm2 # v1[j]
    mulsd   %xmm0, %xmm2           # u1[i]*v1[j]
    movsd   (%r12, %rsi, 8), %xmm3 # v2[j]
    mulsd   %xmm1, %xmm3           # u2[i]*v2[j]
    addsd   %xmm2, %xmm3           # u1*v1 + u2*v2
    movsd   (%rdi), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi)

    incq    %rsi
    jmp     .s1_scalar_loop

.s1_next_row:
    incq    %rdx
    jmp     .s1_outer

    # ==========================================================
    # Step 2: x[i] += beta * A[j*n + i] * y[j]
    #         i.e., x += beta * A^T * y
    # ==========================================================
.s2_start:
    movsd   48(%rsp), %xmm0        # xmm0 = beta
    movq    $0, %rdx               # i = 0 (index into x, column of A)
.s2_outer:
    cmpq    %r13, %rdx
    jge     .s3_start

    movq    $0, %rcx               # j = 0 (row of A)
.s2_inner:
    cmpq    %r13, %rcx
    jge     .s2_next_i

    # Compute address of A[j*n + i]
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    addq    %r14, %rax             # rax = &A[j*n + i]

    movsd   (%rax), %xmm1          # A[j*n+i]
    movsd   (%r9, %rcx, 8), %xmm2  # y[j]
    mulsd   %xmm0, %xmm1           # beta * A[j*n+i]
    mulsd   %xmm2, %xmm1           # beta * A[j*n+i] * y[j]

    leaq    (%r8, %rdx, 8), %rdi   # rdi = &x[i]
    movsd   (%rdi), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rdi)

    incq    %rcx
    jmp     .s2_inner

.s2_next_i:
    incq    %rdx
    jmp     .s2_outer

    # ==========================================================
    # Step 3: x[i] += z[i]
    # ==========================================================
.s3_start:
    movq    88(%rsp), %rax         # n & ~3
    movq    $0, %rdx               # offset in bytes
.s3_vec:
    cmpq    %rax, %rdx
    jge     .s3_scalar

    vmovupd (%r8, %rdx, 8), %ymm0  # x[0..3]
    vmovupd (%rcx, %rdx, 8), %ymm1 # z[0..3]
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r8, %rdx, 8)

    addq    $32, %rdx
    jmp     .s3_vec

.s3_scalar:
    movq    88(%rsp), %rdx         # start index for scalar tail
.s3_scalar_loop:
    cmpq    %r13, %rdx
    jge     .s4_start

    leaq    (%r8, %rdx, 8), %rax   # &x[i]
    leaq    (%rcx, %rdx, 8), %rdi  # &z[i]
    movsd   (%rax), %xmm0
    movsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax)

    incq    %rdx
    jmp     .s3_scalar_loop

    # ==========================================================
    # Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    #         i.e., w += alpha * A * x
    # ==========================================================
.s4_start:
    movsd   40(%rsp), %xmm0        # xmm0 = alpha
    movq    $0, %rdx               # i = 0
.s4_outer:
    cmpq    %r13, %rdx
    jge     .epilogue

    # Compute row base: &A[i*n]
    movq    %rdx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r14, %rax

    # Vector accumulator for dot product
    vxorpd  %ymm2, %ymm2, %ymm2

    # Vector part of dot product
    movq    88(%rsp), %rcx         # n & ~3
    movq    $0, %rsi               # offset in bytes
.s4_dot_vec:
    cmpq    %rcx, %rsi
    jge     .s4_dot_scalar

    leaq    (%rax, %rsi), %rdi     # &A[i*n + j]
    vmovupd (%rdi), %ymm3          # A[i*n+j..j+3]
    vmovupd (%r8, %rsi, 8), %ymm4  # x[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5    # A*x element-wise
    vaddpd  %ymm5, %ymm2, %ymm2    # accumulate

    addq    $32, %rsi
    jmp     .s4_dot_vec

.s4_dot_scalar:
    # Scalar tail of dot product
    movq    88(%rsp), %rsi         # start index
    vxorpd  %xmm1, %xmm1, %xmm1    # scalar accumulator = 0
.s4_dot_scalar_loop:
    cmpq    %r13, %rsi
    jge     .s4_dot_reduce

    leaq    (%rax, %rsi, 8), %rdi  # &A[i*n + j]
    movsd   (%rdi), %xmm3          # A[i*n+j]
    movsd   (%r8, %rsi, 8), %xmm4  # x[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm1           # accumulate

    incq    %rsi
    jmp     .s4_dot_scalar_loop

.s4_dot_reduce:
    # Reduce ymm2 (4 doubles) to a single scalar sum
    vextractf128 $1, %ymm2, %xmm3  # high half: [c, d]
    vextractf128 $0, %ymm2, %xmm4  # low half: [a, b]
    vaddpd  %xmm4, %xmm3, %xmm3    # [a+c, b+d]
    vhaddpd %xmm3, %xmm3, %xmm3    # [total, total, ...]

    # Add scalar tail result
    addsd   %xmm1, %xmm3           # total += scalar_tail

    # Multiply by alpha
    mulsd   %xmm0, %xmm3           # alpha * total

    # Add to w[i]
    leaq    (%r11, %rdx, 8), %rdi  # &w[i]
    movsd   (%rdi), %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%rdi)

    incq    %rdx
    jmp     .s4_outer

.epilogue:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .note.GNU-stack,"",@progbits
