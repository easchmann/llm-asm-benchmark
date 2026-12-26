#include <immintrin.h>
#include <stddef.h>

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * x86-64 System V AMD64 ABI register usage:
 *   RDI = n
 *   RSI = alpha
 *   RDX = beta
 *   RCX = A
 *   R8  = u1
 *   R9  = v1
 *   Stack:
 *     16(%rsp) = u2
 *     24(%rsp) = v2
 *     32(%rsp) = w
 *     40(%rsp) = x
 *     48(%rsp) = y
 *     56(%rsp) = z
 */

.text
.global gemver
.type gemver, @function
.align 32
gemver:
    # Save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12        # r12 = n
    movq    %rcx, %r13        # r13 = A
    movq    %r8,  %r14        # r14 = u1
    movq    %r9,  %r15        # r15 = v1
    movq    16(%rbp), %rbx    # rbx = u2
    movq    24(%rbp), %rbp    # rbp = v2
    movq    32(%rbp), %rdi    # rdi = w
    movq    40(%rbp), %rsi    # rsi = x
    movq    48(%rbp), %r8     # r8  = y
    movq    56(%rbp), %r9     # r9  = z

    # Broadcast alpha and beta to YMM registers
    vmovsd  %xmm1, %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = alpha
    vmovsd  %xmm2, %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = beta

    testq   %r12, %r12
    jle     .Lreturn

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq    %rax, %rax                # i = 0
.L1_i:
    # Load u1[i], u2[i]
    vmovsd  (%r14,%rax,8), %xmm2
    vmovsd  (%rbx,%rax,8), %xmm3
    vbroadcastsd %xmm2, %ymm2         # ymm2 = u1[i]
    vbroadcastsd %xmm3, %ymm3         # ymm3 = u2[i]

    # Row pointer: A + i*n*8
    movq    %r12, %rcx
    imulq   %rax, %rcx                # rcx = i*n
    leaq    (%r13,%rcx,8), %rdx       # rdx = &A[i][0]

    xorq    %rcx, %rcx                # j = 0
    cmpq    $4, %r12
    jl      .L1_tail

.L1_vec:
    vmovupd (%r15,%rcx,8), %ymm4      # v1[j:j+3]
    vmovupd (%rbp,%rcx,8), %ymm5      # v2[j:j+3]

    vmulpd  %ymm2, %ymm4, %ymm4       # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5       # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4       # sum

    vmovupd (%rdx,%rcx,8), %ymm5      # A[i][j:j+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r12, %rcx
    jne     .L1_vec

.L1_tail:
    # Remainder loop
    movq    %r12, %r11
    subq    %rcx, %r11                # r11 = n - j
    jz      .L1_next_i
.L1_scalar:
    vmovsd  (%r15,%rcx,8), %xmm4
    vmovsd  (%rbp,%rcx,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rdx,%rcx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx,8)
    incq    %rcx
    decq    %r11
    jnz     .L1_scalar

.L1_next_i:
    incq    %rax
    cmpq    %r12, %rax
    jne     .L1_i

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ============================================================
    xorq    %rax, %rax                # i = 0
.L2_i:
    vxorpd  %xmm2, %xmm2, %xmm2       # sum = 0
    xorq    %rcx, %rcx                # j = 0
.L2_loop:
    # y[j]
    vmovsd  (%r8,%rcx,8), %xmm3
    # A[j][i] = A[j*n + i]
    movq    %r12, %rdx
    imulq   %rcx, %rdx                # j*n
    addq    %rax, %rdx                # j*n + i
    vmovsd  (%r13,%rdx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .L2_loop

    # Multiply by beta, add to x[i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rsi,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jne     .L2_i

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    xorq    %rax, %rax
    cmpq    $4, %r12
    jl      .L3_tail

.L3_vec:
    vmovupd (%r9,%rax,8), %ymm2       # z
    vmovupd (%rsi,%rax,8), %ymm3      # x
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jne     .L3_vec

.L3_tail:
    movq    %r12, %rcx
    subq    %rax, %rcx                # rcx = n - rax
    jz      .L4_start
.L3_scalar:
    vmovsd  (%r9,%rax,8), %xmm2
    vmovsd  (%rsi,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .L3_scalar

    # ============================================================
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
.L4_start:
    xorq    %rax, %rax                # i = 0
.L4_i:
    vxorpd  %ymm2, %ymm2, %ymm2       # sum vector = 0
    # Row pointer
    movq    %r12, %rcx
    imulq   %rax, %rcx                # i*n
    leaq    (%r13,%rcx,8), %rdx       # rdx = &A[i][0]

    xorq    %rcx, %rcx                # j = 0
    cmpq    $4, %r12
    jl      .L4_tail

.L4_vec:
    vmovupd (%rdx,%rcx,8), %ymm3      # A[i][j:j+3]
    vmovupd (%rsi,%rcx,8), %ymm4      # x[j:j+3]
    vmulpd  %ymm3, %ymm4, %ymm3       # A*x
    vaddpd  %ymm3, %ymm2, %ymm2       # accumulate

    addq    $4, %rcx
    cmpq    %r12, %rcx
    jne     .L4_vec

    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm3              # sum in xmm3

    jmp     .L4_add

.L4_tail:
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar sum
    movq    %r12, %r11
    subq    %rcx, %r11                # r11 = n - j
    jz      .L4_add
.L4_scalar:
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmovsd  (%rsi,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rcx
    decq    %r11
    jnz     .L4_scalar

.L4_add:
    # Multiply by alpha, add to w[i]
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%rdi,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jne     .L4_i

.Lreturn:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
