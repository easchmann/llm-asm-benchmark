# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]
# x2[i] += sum_j A[j*n+i] * y_2[j]
#
# Incoming args (SysV):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

    .globl mvt
    .text
    .type mvt,@function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Save args into stable registers
    movq    %rdi, %rbp      # rbp = n
    movq    %rsi, %r12      # r12 = x1
    movq    %rdx, %r13      # r13 = x2
    movq    %rcx, %r14      # r14 = y_1
    movq    %r8,  %r15      # r15 = y_2
    movq    %r9,  %rbx      # rbx = A

    # ---------------- Part 1: x1[i] += sum_j A[i*n+j]*y_1[j] ----------------
    xorq    %r10, %r10              # r10 = i
.Lp1_row_loop:
    cmpq    %rbp, %r10
    jge     .Lp1_done

    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r11     # r11 = &A[i*n]   (row base)

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    xorpd   %xmm1, %xmm1            # scalar accumulator (for tail)
    xorq    %rcx, %rcx              # j = 0

    movq    %rbp, %r9
    andq    $-4, %r9                # n rounded down to multiple of 4

.Lp1_vec_loop:
    cmpq    %r9, %rcx
    jge     .Lp1_tail_start
    vmovupd (%r11,%rcx,8), %ymm2
    vmovupd (%r14,%rcx,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0
    addq    $4, %rcx
    jmp     .Lp1_vec_loop

.Lp1_tail_start:
    # horizontal sum of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0     # xmm0 = low128 + high128 (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of 2 -> scalar sum
    vmovsd  %xmm0, %xmm1            # xmm1 = partial sum

.Lp1_tail_loop:
    cmpq    %rbp, %rcx
    jge     .Lp1_store
    vmovsd  (%r11,%rcx,8), %xmm2
    vmovsd  (%r14,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    jmp     .Lp1_tail_loop

.Lp1_store:
    vmovsd  (%r12,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r10,8)

    incq    %r10
    jmp     .Lp1_row_loop

.Lp1_done:
    # ---------------- Part 2: x2[i] += sum_j A[j*n+i]*y_2[j] ----------------
    # Initialize an accumulator array in-place: we add directly to x2.
    # Strategy: for each j, add y_2[j] * A[j*n + i] to x2[i] for all i (vectorized over i).
    xorq    %r10, %r10              # r10 = j
.Lp2_j_loop:
    cmpq    %rbp, %r10
    jge     .Lp2_done

    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r11     # r11 = &A[j*n]  (row base, contiguous in i)

    vmovsd  (%r15,%r10,8), %xmm0    # scalar y_2[j]
    vbroadcastsd %xmm0, %ymm0       # broadcast to all lanes

    xorq    %rcx, %rcx              # i = 0
    movq    %rbp, %r9
    andq    $-4, %r9

.Lp2_vec_loop:
    cmpq    %r9, %rcx
    jge     .Lp2_tail_loop
    vmovupd (%r11,%rcx,8), %ymm1    # A[j*n + i .. i+3]
    vmovupd (%r13,%rcx,8), %ymm2    # x2[i..i+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp2_vec_loop

.Lp2_tail_loop:
    cmpq    %rbp, %rcx
    jge     .Lp2_next_j
    vmovsd  (%r11,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lp2_tail_loop

.Lp2_next_j:
    incq    %r10
    jmp     .Lp2_j_loop

.Lp2_done:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

.Ldone:
    retq
    .size mvt, .-mvt
