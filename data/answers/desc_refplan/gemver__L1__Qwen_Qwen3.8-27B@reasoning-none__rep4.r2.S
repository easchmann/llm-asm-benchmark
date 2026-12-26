    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    # Now 7 pushes = 56 bytes

    # Arguments on original stack:
    # [rsp+56+8]  = w  (original [rsp+8])
    # [rsp+56+16] = x
    # [rsp+56+24] = y
    # [rsp+56+32] = z

    # Load w, x, y, z
    movq    64(%rsp), %r10      # w
    movq    72(%rsp), %r11      # x
    movq    80(%rsp), %rbx      # y
    movq    88(%rsp), %r12      # z

    # Save alpha and beta to stack
    # Use 16 bytes of extra stack for alpha and beta
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)     # beta

    # n = rdi, A = rsi, u1 = rdx, v1 = rcx, u2 = r8, v2 = r9
    # Compute n4 = n & -4 (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax, %r15    # r15 = n & -4

    # Step 1: Update A
    # for i = 0..n-1:
    #   for j = 0..n-1:
    #     A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]

    xorq    %r14, %r14
.Ls1_i:
    cmpq    %rdi, %r14
    jge     .Ls1_done

    # Compute A row pointer: r13 = rsi + i*n*8
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    # Load u1[i] and u2[i]
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rdx, %rax), %xmm0   # u1[i]
    movsd   (%r8, %rax), %xmm1    # u2[i]
    vpbroadcastq  %xmm0, %ymm0    # broadcast u1[i] to ymm0
    vpbroadcastq  %xmm1, %ymm1    # broadcast u2[i] to ymm1

    # Vector part: process 4 elements at a time
    xorq    %rax, %rax
.Ls1_j_vec:
    cmpq    %r15, %rax
    jge     .Ls1_j_tail
    # Load v1[j..j+3] and v2[j..j+3]
    vmovupd (%rcx, %rax, 8), %ymm2
    vmovupd (%r9, %rax, 8), %ymm3
    # Compute u1*v1 and u2*v2
    vmulpd  %ymm0, %ymm2, %ymm4
    vmulpd  %ymm1, %ymm3, %ymm5
    # Load A[i][j..j+3]
    vmovupd (%r13, %rax, 8), %ymm6
    # A = A + u1*v1 + u2*v2
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    # Store back
    vmovupd %ymm6, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Ls1_j_vec

.Ls1_j_tail:
    # Scalar tail
    cmpq    %rdi, %rax
    jge     .Ls1_i_next
.Ls1_j_tail_loop:
    # rax = j
    movq    %rax, %r12
    shlq    $3, %r12
    # Load v1[j], v2[j], A[i][j]
    movsd   (%rcx, %r12), %xmm2
    movsd   (%r9, %r12), %xmm3
    movsd   (%r13, %r12), %xmm4
    # Load u1[i] and u2[i] for scalar use
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rdx, %rax), %xmm5    # u1[i]
    movsd   (%r8, %rax), %xmm6     # u2[i]
    # Compute
    vmulpd  %xmm5, %xmm2, %xmm7    # u1[i]*v1[j]
    vmulpd  %xmm6, %xmm3, %xmm2    # u2[i]*v2[j]
    vaddpd  %xmm7, %xmm4, %xmm4    # A + u1*v1
    vaddpd  %xmm2, %xmm4, %xmm4    # A + u1*v1 + u2*v2
    movsd   %xmm4, (%r13, %r12)
    addq    $1, %rax
    # Restore rax to be the column index for next iteration
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ls1_j_tail_loop

.Ls1_i_next:
    addq    $1, %r14
    jmp     .Ls1_i

.Ls1_done:
    # Step 2: x += beta * A^T y
    # for r = 0..n-1:
    #   t = beta * y[r]
    #   for c = 0..n-1:
    #     x[c] += t * A[r][c]

    xorq    %r14, %r14
.Ls2_r:
    cmpq    %rdi, %r14
    jge     .Ls2_done

    # t = beta * y[r]
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rbx, %rax), %xmm0   # y[r]
    movsd   8(%rsp), %xmm1        # beta
    vmulpd  %xmm1, %xmm0, %xmm0   # t = beta * y[r]
    vpbroadcastq  %xmm0, %ymm0    # broadcast t

    # A row r pointer
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    # Column loop
    xorq    %rax, %rax
.Ls2_c_vec:
    cmpq    %r15, %rax
    jge     .Ls2_c_tail
    # Load A[r][c..c+3]
    vmovupd (%r13, %rax, 8), %ymm1
    # t * A
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load x[c..c+3]
    vmovupd (%r11, %rax, 8), %ymm2
    # x += t*A
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .Ls2_c_vec

.Ls2_c_tail:
    cmpq    %rdi, %rax
    jge     .Ls2_r_next
.Ls2_c_tail_loop:
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r13, %r12), %xmm1   # A[r][c]
    # Need to reload t in scalar form
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rbx, %rax), %xmm0   # y[r]
    movsd   8(%rsp), %xmm3        # beta
    vmulpd  %xmm3, %xmm0, %xmm0   # t = beta * y[r]
    vmulpd  %xmm0, %xmm1, %xmm1   # t * A[r][c]
    movsd   (%r11, %r12), %xmm2   # x[c]
    vaddpd  %xmm1, %xmm2, %xmm2   # x[c] + t*A[r][c]
    movsd   %xmm2, (%r11, %r12)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ls2_c_tail_loop

.Ls2_r_next:
    addq    $1, %r14
    jmp     .Ls2_r

.Ls2_done:
    # Step 3: x += z
    # for c = 0..n-1: x[c] += z[c]
    # x = r11, z = r12

    xorq    %rax, %rax
.Ls3_c_vec:
    cmpq    %r15, %rax
    jge     .Ls3_c_tail
    vmovupd (%r12, %rax, 8), %ymm0   # z[c..c+3]
    vmovupd (%r11, %rax, 8), %ymm1   # x[c..c+3]
    vaddpd  %ymm0, %ymm1, %ymm1      # x + z
    vmovupd %ymm1, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .Ls3_c_vec

.Ls3_c_tail:
    cmpq    %rdi, %rax
    jge     .Ls3_done
.Ls3_c_tail_loop:
    movq    %rax, %r14
    shlq    $3, %r14
    movsd   (%r12, %r14), %xmm0   # z[c]
    movsd   (%r11, %r14), %xmm1   # x[c]
    vaddpd  %xmm0, %xmm1, %xmm1   # x + z
    movsd   %xmm1, (%r11, %r14)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ls3_c_tail_loop

.Ls3_done:
    # Step 4: w += alpha * A x
    # for i = 0..n-1:
    #   d = dot product of A row i with x
    #   w[i] += alpha * d
    # w = r10, x = r11, A = rsi, alpha at 0(%rsp)

    xorq    %r14, %r14
.Ls4_i:
    cmpq    %rdi, %r14
    jge     .Ls4_done

    # A row i pointer
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    # Dot product: d = sum_j A[i][j] * x[j]
    # Use ymm0 as 4-lane accumulator
    vpxor   %ymm0, %ymm0, %ymm0   # zero accumulator

    xorq    %rax, %rax
.Ls4_j_vec:
    cmpq    %r15, %rax
    jge     .Ls4_j_tail
    vmovupd (%r13, %rax, 8), %ymm1   # A[i][j..j+3]
    vmovupd (%r11, %rax, 8), %ymm2   # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3      # A*x
    vaddpd  %ymm3, %ymm0, %ymm0      # accumulate
    addq    $4, %rax
    jmp     .Ls4_j_vec

.Ls4_j_tail:
    # Scalar tail: accumulate into scalar_sum
    # Need to zero a scalar accumulator
    xorpd   %xmm5, %xmm5            # xmm5 = 0.0
    cmpq    %rdi, %rax
    jge     .Ls4_reduce
.Ls4_j_tail_loop:
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r13, %r12), %xmm1     # A[i][j]
    movsd   (%r11, %r12), %xmm2     # x[j]
    vmulpd  %xmm1, %xmm2, %xmm3     # A[i][j]*x[j]
    vaddpd  %xmm3, %xmm5, %xmm5     # scalar_sum += ...
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ls4_j_tail_loop

.Ls4_reduce:
    # Reduce ymm0 (4 lanes) to scalar
    # ymm0 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [d2, d3]
    # xmm0 = [d0, d1]
    # Use haddpd to sum pairs
    vmovapd %xmm0, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # [d0+d1, d0+d1]
    vmovapd %xmm1, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3     # [d2+d3, d2+d3]
    # Add low qwords
    vaddsd  %xmm3, %xmm2, %xmm2     # (d0+d1) + (d2+d3)
    # Add scalar_sum
    vaddsd  %xmm5, %xmm2, %xmm2     # d = total

    # w[i] += alpha * d
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%r10, %rax), %xmm0     # w[i]
    movsd   0(%rsp), %xmm1          # alpha
    vmulpd  %xmm1, %xmm2, %xmm2     # alpha * d
    vaddsd  %xmm2, %xmm0, %xmm0     # w[i] + alpha*d
    movsd   %xmm0, (%r10, %rax)

    addq    $1, %r14
    jmp     .Ls4_i

.Ls4_done:
    # Epilogue
    vzeroupper
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemver, .-gemver
