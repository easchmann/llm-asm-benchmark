.globl mm2

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta, double *tmp,
#          const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8  = tmp
#   r9  = A
#   stack: B at 8(%rsp), C at 16(%rsp), D at 24(%rsp)
#
# Computes:
#   tmp = alpha * (A * B)
#   D   = beta * D + tmp * C
#
# Implementation uses scalar loops for correctness.
# AVX is not needed; scalar SSE2/AVX instructions used.

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy dimensions to callee-saved registers
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %rbp          # rbp = nj
    movq %rdx, %r12          # r12 = nk
    movq %rcx, %r13          # r13 = nl
    movq %r8, %r14           # r14 = tmp
    movq %r9, %r15           # r15 = A

    # Load B, C, D from stack (after pushes offsets increased by 48)
    movq 56(%rsp), %rdi      # rdi = B
    movq 64(%rsp), %rsi      # rsi = C
    movq 72(%rsp), %rdx      # rdx = D

    # -----------------------------------------------------------------
    # Stage 1: tmp = alpha * (A * B)
    #   for i in 0..ni-1
    #     for j in 0..nj-1
    #       sum = dot(A[i][*], B[*][j])
    #       tmp[i][j] = alpha * sum
    # -----------------------------------------------------------------

    xorl %ecx, %ecx             # i = 0
.L_outer_A:
    cmpq %rbx, %rcx
    jge .L_end_outer_A

    # Compute pointer to A row i: A + i*nk
    movq %r15, %r9              # r9 = A
    movq %rcx, %rax
    imulq %r12, %rax            # i*nk
    shlq $3, %rax
    addq %rax, %r9              # r9 = &A[i][0]

    xorl %r8d, %r8d             # j = 0
.L_mid_A:
    cmpq %rbp, %r8
    jge .L_next_i_A

    # Compute pointer to B column j: B + j (stride nj)
    movq %rdi, %r10             # r10 = B
    movq %r8, %rax
    shlq $3, %rax
    addq %rax, %r10             # r10 = &B[0][j]

    # Compute pointer to tmp[i][j]: tmp + (i*nj + j)
    movq %r14, %r11
    movq %rcx, %rax
    imulq %rbp, %rax            # i*nj
    addq %r8, %rax              # +j
    shlq $3, %rax
    addq %rax, %r11             # r11 = &tmp[i][j]

    # Initialize scalar sum = 0.0
    vxorpd %xmm2, %xmm2, %xmm2

    xorl %eax, %eax             # k = 0
.L_k_loop_A:
    cmpq %r12, %rax
    jge .L_store_tmp_A

    # Load A[i][k] from r9 + k*8
    vmovsd (%r9,%rax,8), %xmm3

    # Load B[k][j] = B + k*nj + j
    movq %rdi, %rsi             # rsi = B
    movq %rax, %rdx
    imulq %rbp, %rdx            # k*nj
    addq %r8, %rdx              # +j
    shlq $3, %rdx
    addq %rdx, %rsi             # rsi = &B[k][j]
    vmovsd (%rsi), %xmm4

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2   # sum += A[i][k]*B[k][j]

    incq %rax
    jmp .L_k_loop_A

.L_store_tmp_A:
    # tmp[i][j] = alpha * sum
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r11)

    incq %r8                     # j++
    jmp .L_mid_A

.L_next_i_A:
    incq %rcx                    # i++
    jmp .L_outer_A

.L_end_outer_A:

    # -----------------------------------------------------------------
    # Stage 2: D = beta*D + tmp * C
    #   for i in 0..ni-1
    #     for l in 0..nl-1
    #       sum = dot(tmp[i][*], C[*][l])
    #       D[i][l] = beta*D[i][l] + sum
    # -----------------------------------------------------------------

    xorl %ecx, %ecx             # i = 0
.L_outer_B:
    cmpq %rbx, %rcx
    jge .L_end_outer_B

    xorl %r8d, %r8d             # l = 0
.L_mid_B:
    cmpq %r13, %r8
    jge .L_next_i_B

    # Initialize sum = 0.0
    vxorpd %xmm2, %xmm2, %xmm2

    xorl %eax, %eax             # j = 0
.L_j_loop_B:
    cmpq %rbp, %rax
    jge .L_store_D

    # Load tmp[i][j] = tmp + i*nj + j
    movq %r14, %rsi
    movq %rcx, %rdx
    imulq %rbp, %rdx            # i*nj
    addq %rax, %rdx             # +j
    shlq $3, %rdx
    addq %rdx, %rsi
    vmovsd (%rsi), %xmm3

    # Load C[j][l] = C + j*nl + l
    movq 64(%rsp), %rdi         # reload C (we clobbered rsi/rdi)
    movq %rax, %rdx
    imulq %r13, %rdx            # j*nl
    addq %r8, %rdx              # +l
    shlq $3, %rdx
    addq %rdx, %rdi
    vmovsd (%rdi), %xmm4

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2   # sum += tmp[i][j]*C[j][l]

    incq %rax
    jmp .L_j_loop_B

.L_store_D:
    # D[i][l] = beta*D[i][l] + sum
    movq 72(%rsp), %rdi         # reload D
    movq %rcx, %rdx
    imulq %r13, %rdx            # i*nl
    addq %r8, %rdx              # +l
    shlq $3, %rdx
    addq %rdx, %rdi             # &D[i][l]

    vmovsd (%rdi), %xmm3        # D_old
    vmulsd %xmm1, %xmm3, %xmm3   # beta*D_old
    vaddsd %xmm3, %xmm2, %xmm2   # + sum
    vmovsd %xmm2, (%rdi)

    incq %r8                    # l++
    jmp .L_mid_B

.L_next_i_B:
    incq %rcx
    jmp .L_outer_B

.L_end_outer_B:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
