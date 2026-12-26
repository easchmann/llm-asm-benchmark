.globl gemm
.text

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
gemm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save the arguments and convert to registers we can modify
    movq  %rdi, %r15          # ni
    movq  %rsi, %r14          # nj
    movq  %rdx, %r13          # nk
    movsd %xmm0, %xmm2        # alpha in xmm2
    movsd %xmm1, %xmm3        # beta in xmm3

    # We'll keep pointers in registers:
    # r12 = C, rbx = A, r10 = B (will be moved later)
    movq  %rcx, %r12          # C
    movq  %r8,  %rbx          # A
    movq  %r9,  %r10          # B

    # Step 1: Multiply C by beta (C = beta * C)
    movq  %r15, %rax          # ni
    imulq %r14, %rax          # total elements = ni * nj
    xor   %rcx, %rcx          # i = 0
beta_loop:
    cmpq  %rax, %rcx
    jge   beta_done
    movsd (%r12,%rcx,8), %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, (%r12,%rcx,8)
    incq  %rcx
    jmp   beta_loop
beta_done:

    # Step 2: Perform C += alpha * A * B
    movq  %r15, %rcx          # i = 0 (row of C)
row_loop:
    cmpq  %r15, %rcx
    jge   done
    xor   %rdx, %rdx          # j = 0 (column of C)
col_loop:
    cmpq  %r14, %rdx
    jge   next_row

    # Compute sum = 0
    xorpd %xmm4, %xmm4        # accumulator

    xor   %r11, %r11          # k = 0
k_loop:
    cmpq  %r13, %r11
    jge   k_done

    # Load A[i][k] = A[i*nk + k]
    movq  %rcx, %rsi
    imulq %r13, %rsi
    addq  %r11, %rsi
    movsd (%rbx,%rsi,8), %xmm5

    # Load B[k][j] = B[k*nj + j]
    movq  %r11, %rdi
    imulq %r14, %rdi
    addq  %rdx, %rdi
    movsd (%r10,%rdi,8), %xmm6

    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4

    incq  %r11
    jmp   k_loop
k_done:

    # sum *= alpha
    mulsd %xmm2, %xmm4

    # C[i][j] += sum
    movq  %rcx, %rsi
    imulq %r14, %rsi
    addq  %rdx, %rsi
    movsd (%r12,%rsi,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r12,%rsi,8)

    incq  %rdx
    jmp   col_loop

next_row:
    incq  %rcx
    jmp   row_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
