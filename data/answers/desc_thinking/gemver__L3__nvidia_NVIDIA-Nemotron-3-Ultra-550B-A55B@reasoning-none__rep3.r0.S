#include <x86intrin.h>

.globl gemver
.type gemver, @function
gemver:
    # void gemver(long n, double alpha, double beta,
    #             double *A, const double *u1, const double *v1,
    #             const double *u2, const double *v2,
    #             double *w, double *x,
    #             const double *y, const double *z)

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register assignment:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # Stack: w (8), x (16), y (24), z (32) relative to %rbp after push

    movq %rdi, %rbx          # %rbx = n
    movq %rsi, %r12          # %r12 = A
    movq %rdx, %r13          # %r13 = u1
    movq %rcx, %r14          # %r14 = v1
    movq %r8,  %r15          # %r15 = u2

    # Save stack arguments
    movq 48(%rsp), %r8       # %r8 = v2 (5th pushed reg + 5*8=40? Let's calculate)
    # Stack layout on entry:
    # 0(%rsp) = return addr
    # After 5 pushes (rbx, r12, r13, r14, r15): %rsp points to r15
    # 0(%rsp)=r15, 8(%rsp)=r14, 16(%rsp)=r13, 24(%rsp)=r12, 32(%rsp)=rbx, 40(%rsp)=ret addr
    # Args on stack: w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp)
    movq 48(%rsp), %r9       # %r9 = w
    movq 56(%rsp), %r10      # %r10 = x
    movq 64(%rsp), %r11      # %r11 = y
    movq 72(%rsp), %rdi      # %rdi = z (temporarily, will move)

    # Broadcast alpha and beta to YMM registers
    vmovsd %xmm0, %xmm3      # xmm3 = alpha
    vbroadcastsd %xmm3, %ymm3 # ymm3 = [alpha, alpha, alpha, alpha]
    vmovsd %xmm1, %xmm4      # xmm4 = beta
    vbroadcastsd %xmm4, %ymm4 # ymm4 = [beta, beta, beta, beta]

    # Pre-load v2
    movq %r9, %r9            # v2 already in r9? No, r9 is v2. r9=w.
    # Correction:
    # r8 = v2
    # r9 = w
    # r10 = x
    # r11 = y
    # rdi = z
    movq %r8, %r8            # v2 in r8

    # === Phase 1: A += u1*v1^T + u2*v2^T ===
    # Loop i from 0 to n-1
    xorq %rax, %rax          # i = 0
.L_outer_rank1:
    cmpq %rbx, %rax
    jge .L_end_outer_rank1

    # Load u1[i], u2[i]
    vmovsd (%r13,%rax,8), %xmm5   # u1[i]
    vmovsd (%r15,%rax,8), %xmm6   # u2[i]
    vbroadcastsd %xmm5, %ymm5     # ymm5 = u1[i]
    vbroadcastsd %xmm6, %ymm6     # ymm6 = u2[i]

    # Inner loop j, step 4
    xorq %rdx, %rdx          # j = 0
.L_inner_rank1:
    leaq (%r12,%rax,8), %rcx # rcx = A + i*n*8
    # Check if j+4 <= n
    leaq 4(%rdx), %rsi
    cmpq %rbx, %rsi
    jg .L_inner_rank1_scalar

    # Vector load v1[j:j+3], v2[j:j+3]
    vmovupd (%r14,%rdx,8), %ymm0
    vmovupd (%r8,%rdx,8), %ymm1   # v2 in r8

    # Load A[i, j:j+3]
    vmovupd (%rcx,%rdx,8), %ymm7

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd %ymm0, %ymm5, %ymm0    # u1[i]*v1
    vmulpd %ymm1, %ymm6, %ymm1    # u2[i]*v2
    vaddpd %ymm1, %ymm0, %ymm0    # sum
    vaddpd %ymm7, %ymm0, %ymm7    # A + sum

    # Store
    vmovupd %ymm7, (%rcx,%rdx,8)

    addq $4, %rdx
    jmp .L_inner_rank1

.L_inner_rank1_scalar:
    cmpq %rbx, %rdx
    jge .L_next_i_rank1
    # Scalar cleanup
    vmovsd (%r14,%rdx,8), %xmm0   # v1[j]
    vmovsd (%r8,%rdx,8), %xmm1    # v2[j]
    vmulsd %xmm5, %xmm0, %xmm0    # u1[i]*v1[j]
    vmulsd %xmm6, %xmm1, %xmm1    # u2[i]*v2[j]
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd (%rcx,%rdx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rdx,8)
    incq %rdx
    jmp .L_inner_rank1_scalar

.L_next_i_rank1:
    incq %rax
    jmp .L_outer_rank1

.L_end_outer_rank1:

    # === Phase 2: x = x + beta * A^T * y + z ===
    # We compute A^T * y: for each j, sum_i A[i,j] * y[i]
    # Then x[j] += beta * sum + z[j]

    # Initialize x with z (x += z), then add beta*A^T*y
    # Or compute t = beta*A^T*y, then x += t + z
    # Better: x += z first (scalar/vector), then x += beta*A^T*y
    # But A^T access is strided. We'll do j outer loop.

    xorq %rax, %rax          # j = 0
.L_outer_aty:
    cmpq %rbx, %rax
    jge .L_end_outer_aty

    # Load z[j]
    vmovsd (%rdi,%rax,8), %xmm0   # z[j]
    vmovsd (%r10,%rax,8), %xmm1   # x[j]
    vaddsd %xmm0, %xmm1, %xmm1    # x[j] + z[j]
    vmovsd %xmm1, (%r10,%rax,8)   # store back x[j] = x[j] + z[j]

    # Now compute (A^T*y)[j] = sum_i A[i,j]*y[i]
    xorpd %xmm7, %xmm7            # accumulator = 0

    xorq %rdx, %rdx              # i = 0
.L_inner_aty:
    leaq 4(%rdx), %rsi
    cmpq %rbx, %rsi
    jg .L_inner_aty_scalar

    # Load y[i:i+3]
    vmovupd (%r11,%rdx,8), %ymm0
    # Load A[i:i+3, j] - strided!
    # We need to gather or load scalar. No gather in AVX2.
    # Load 4 elements separately.
    vmovsd (%r12,%rdx,8), %xmm1       # A[i, j] - wait, A is row major: A[i*n + j]
    # Address: A + (i*n + j)*8 = A + i*n*8 + j*8
    # For fixed j, varying i: stride n*8
    # This is terrible for vectorization.
    # But we must do it.
    # Let's do scalar loop for inner_aty.
    jmp .L_inner_aty_scalar_entry

.L_inner_aty_scalar:
    # Scalar loop for i
    vmovsd (%r11,%rdx,8), %xmm0       # y[i]
    # A[i,j] = A[i*n + j]
    leaq (%r12,%rdx,8), %rcx          # rcx = A + i*8? No, A + i*n*8
    # We need n in register. %rbx = n.
    imulq %rbx, %rdx, %rsi            # rsi = i*n
    leaq (%r12,%rsi,8), %rcx          # rcx = A + i*n*8
    vmovsd (%rcx,%rax,8), %xmm1       # A[i,j]
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm7, %xmm7
    incq %rdx
    cmpq %rbx, %rdx
    jl .L_inner_aty_scalar
    jmp .L_done_aty_inner

.L_inner_aty_scalar_entry:
    # This label is jumped to from vector check fail
    # Just fall through to scalar loop
    jmp .L_inner_aty_scalar

.L_done_aty_inner:
    # Multiply by beta and add to x[j]
    vmulsd %xmm4, %xmm7, %xmm7        # beta * sum
    vaddsd %xmm7, %xmm1, %xmm1        # x[j] already has x+z? Wait.
    # We loaded x[j] into xmm1, added z, stored back.
    # Now xmm1 has x[j]+z[j]. Add beta*sum.
    vaddsd %xmm7, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rax,8)

    incq %rax
    jmp .L_outer_aty

.L_end_outer_aty:

    # === Phase 3: w = w + alpha * A * x ===
    # A is now updated. x is updated.
    # w[i] += alpha * sum_j A[i,j] * x[j]
    # Row-major A, good for vectorization.

    xorq %rax, %rax          # i = 0
.L_outer_axy:
    cmpq %rbx, %rax
    jge .L_end_outer_axy

    xorpd %xmm7, %xmm7       # accumulator for w[i] addition (alpha * sum)

    xorq %rdx, %rdx          # j = 0
.L_inner_axy:
    leaq 4(%rdx), %rsi
    cmpq %rbx, %rsi
    jg .L_inner_axy_scalar

    # Load A[i, j:j+3]
    leaq (%r12,%rax,8), %rcx     # rcx = A + i*n*8? No, A + i*8? Wait.
    # A is row major: row i starts at A + i*n*8
    # We need i*n. %rax = i, %rbx = n.
    imulq %rbx, %rax, %rsi       # rsi = i*n
    leaq (%r12,%rsi,8), %rcx     # rcx = A + i*n*8 (row i start)
    # Now load 4 elements from row i at offset j
    vmovupd (%rcx,%rdx,8), %ymm0

    # Load x[j:j+3]
    vmovupd (%r10,%rdx,8), %ymm1

    # Multiply and accumulate
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm7, %ymm7   # ymm7 accumulates 4 partial sums

    addq $4, %rdx
    jmp .L_inner_axy

.L_inner_axy_scalar:
    cmpq %rbx, %rdx
    jge .L_done_axy_inner

    # Scalar cleanup
    imulq %rbx, %rax, %rsi       # rsi = i*n
    leaq (%r12,%rsi,8), %rcx     # row i start
    vmovsd (%rcx,%rdx,8), %xmm0  # A[i,j]
    vmovsd (%r10,%rdx,8), %xmm1  # x[j]
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7
    incq %rdx
    jmp .L_inner_axy_scalar

.L_done_axy_inner:
    # Horizontal sum of ymm7
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7  # xmm7[0] = sum
    vmovsd %xmm7, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0   # alpha * sum

    # Add to w[i]
    vmovsd (%r9,%rax,8), %xmm1   # w[i]
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rax,8)

    incq %rax
    jmp .L_outer_axy

.L_end_outer_axy:

    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gemver, .-gemver
