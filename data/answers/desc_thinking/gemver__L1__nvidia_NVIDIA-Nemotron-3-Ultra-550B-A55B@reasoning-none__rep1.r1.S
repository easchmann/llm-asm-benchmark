.section .text
.global gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)

gemver:
    # Prologue: Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument mapping (System V AMD64 ABI)
    # RDI = n, XMM0 = alpha, XMM1 = beta
    # RCX = A, R8 = u1, R9 = v1
    # Stack (relative to RBP after pushes):
    # [RBP+16] = return address
    # [RBP+24] = old RBP
    # [RBP+32] = rbx, [RBP+40] = r12, [RBP+48] = r13, [RBP+56] = r14, [RBP+64] = r15
    # Arguments on stack start at RBP + 72 (8 * 5 saved regs + 8 rbp + 8 ret = 56? Wait)
    # pushq %rbp (8), movq %rsp,%rbp. Stack: [rbp] = old rbp, [rbp+8] = ret addr.
    # push rbx, r12, r13, r14, r15 (5*8=40 bytes).
    # RSP = RBP - 40.
    # Args on stack: u2 (8), v2 (16), w (24), x (32), y (40), z (48) relative to RBP+16? No.
    # Caller pushes args 7-12 on stack.
    # At function entry (before prologue): RSP points to ret addr.
    # Arg 7 (u2) at 8(%rsp), Arg 8 (v2) at 16(%rsp), Arg 9 (w) at 24(%rsp), Arg 10 (x) at 32(%rsp), Arg 11 (y) at 40(%rsp), Arg 12 (z) at 48(%rsp).
    # After pushq %rbp (RSP-8), movq %rsp,%rbp. RBP points to saved RBP.
    # Ret addr at 8(%rbp).
    # Arg 7 at 16(%rbp), Arg 8 at 24(%rbp), Arg 9 at 32(%rbp), Arg 10 at 40(%rbp), Arg 11 at 48(%rbp), Arg 12 at 56(%rbp).
    # After 5 more pushes (rbx, r12, r13, r14, r15), RBP unchanged.
    # So offsets from RBP are correct: 16, 24, 32, 40, 48, 56.

    movq %rdi, %rbx          # %rbx = n
    movsd %xmm0, %xmm13      # %xmm13 = alpha
    movsd %xmm1, %xmm14      # %xmm14 = beta
    movq %rcx, %r12          # %r12 = A
    movq %r8, %r13           # %r13 = u1
    movq %r9, %r14           # %r14 = v1

    movq 16(%rbp), %r8       # u2
    movq 24(%rbp), %r9       # v2
    movq 32(%rbp), %r10      # w
    movq 40(%rbp), %r11      # x
    movq 48(%rbp), %r15      # y
    movq 56(%rbp), %rdi      # z

    testq %rbx, %rbx
    jle .L_epilogue          # n <= 0 check (though n >= 1 per spec)

    # ============================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Outer loop i, Inner loop j vectorized by 4 (AVX2)
    # ============================================================
    xorl %eax, %eax          # i = 0
.L_p1_outer:
    # Compute row base pointer: RowBase = A + i * n * 8
    movq %rax, %rcx
    imulq %rbx, %rcx         # %rcx = i * n
    leaq (%r12,%rcx,8), %rsi # %rsi = RowBase

    # Broadcast u1[i] and u2[i] to YMM registers
    vmovsd (%r13,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0        # ymm0 = u1[i]
    vmovsd (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1        # ymm1 = u2[i]

    xorl %ecx, %ecx          # j = 0
.L_p1_inner_vec:
    # Load v1[j..j+3], v2[j..j+3]
    vmovupd (%r14,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3

    # Compute u1[i]*v1[j] + u2[i]*v2[j] using FMA
    vmulpd %ymm2, %ymm0, %ymm2
    vfmadd231pd %ymm3, %ymm1, %ymm2   # ymm2 = u1*v1 + u2*v2

    # Load A[i][j..j+3], add update, store
    vmovupd (%rsi,%rcx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)

    addq $4, %rcx
    cmpq %rbx, %rcx
    jb .L_p1_inner_vec

    # Remainder loop for j (n % 4 != 0)
    movq %rcx, %rdx          # j
.L_p1_inner_rem:
    cmpq %rbx, %rdx
    jge .L_p1_outer_next
    vmovsd (%r14,%rdx,8), %xmm2
    vmovsd (%r9,%rdx,8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vfmadd231sd %xmm3, %xmm1, %xmm2
    vmovsd (%rsi,%rdx,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi,%rdx,8)
    incq %rdx
    jmp .L_p1_inner_rem

.L_p1_outer_next:
    incq %rax
    cmpq %rbx, %rax
    jb .L_p1_outer

    # ============================================================
    # Phase 2: x <- x + beta * A^T * y
    # x[i] += beta * sum_j A[j][i] * y[j]
    # Phase 3: x[i] += z[i]
    # Combined scalar loop (strided access on A, not easily vectorizable efficiently without gathers)
    # ============================================================
    xorl %eax, %eax          # i = 0
.L_p23_outer:
    vxorpd %xmm0, %xmm0, %xmm0   # xmm0 = sum = 0
    xorl %ecx, %ecx              # j = 0
.L_p23_inner:
    # Index = j * n + i
    movq %rcx, %rdx
    imulq %rbx, %rdx             # %rdx = j * n
    addq %rax, %rdx              # %rdx = j*n + i
    vmovsd (%r12,%rdx,8), %xmm1  # A[j][i]
    vmovsd (%r15,%rcx,8), %xmm2  # y[j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    cmpq %rbx, %rcx
    jb .L_p23_inner

    # sum in xmm0. Multiply beta, add to x[i], add z[i]
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd (%r11,%rax,8), %xmm1  # x[i]
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi,%rax,8), %xmm0  # z[i]
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rax,8)  # x[i] = ...

    incq %rax
    cmpq %rbx, %rax
    jb .L_p23_outer

    # ============================================================
    # Phase 4: w += alpha * A * x
    # w[i] += alpha * sum_j A[i][j] * x[j]
    # Row major access on A and x. Vectorize inner j by 4.
    # ============================================================
    vbroadcastsd %xmm13, %ymm13     # ymm13 = alpha (broadcast)
    xorl %eax, %eax                 # i = 0
.L_p4_outer:
    # Row base
    movq %rax, %rcx
    imulq %rbx, %rcx                # %rcx = i * n
    leaq (%r12,%rcx,8), %rsi        # %rsi = RowBase = A + i*n*8

    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = vector accumulator
    xorl %ecx, %ecx                 # j = 0
.L_p4_inner_vec:
    # Load A[i][j:j+3], x[j:j+3]
    vmovupd (%rsi,%rcx,8), %ymm1    # A row segment
    vmovupd (%r11,%rcx,8), %ymm2    # x segment

    # FMA: acc += A * x
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rcx
    cmpq %rbx, %rcx
    jb .L_p4_inner_vec

    # Horizontal sum of ymm0 (4 doubles -> 1 double)
    vhaddpd %ymm0, %ymm0, %ymm0     # Lanes: [a+b, c+d, a+b, c+d]
    vperm2f128 $1, %ymm0, %ymm0, %ymm1 # Swap 128-bit lanes
    vaddpd %ymm1, %ymm0, %ymm0      # Lanes: [a+b+c+d, ...]
    vhaddpd %ymm0, %ymm0, %ymm0     # Lanes: [sum, sum, ...]
    vmovsd %xmm0, %xmm1             # Scalar sum

    # Multiply alpha
    vmulsd %xmm13, %xmm1, %xmm1

    # Add to w[i]
    vmovsd (%r10,%rax,8), %xmm0     # w[i]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)     # w[i]

    # Remainder loop for j
    movq %rcx, %rdx
.L_p4_inner_rem:
    cmpq %rbx, %rdx
    jge .L_p4_outer_next
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd (%r11,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0      # Accumulate in xmm0 (scalar)
    incq %rdx
    jmp .L_p4_inner_rem

.L_p4_outer_next:
    incq %rax
    cmpq %rbx, %rax
    jb .L_p4_outer

.L_epilogue:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
