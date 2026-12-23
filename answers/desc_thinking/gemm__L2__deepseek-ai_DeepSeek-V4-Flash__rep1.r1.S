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
#   r8 = A
#   r9 = B
gemm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq  %rdi, %r15          # ni
    movq  %rsi, %r14          # nj
    movq  %rdx, %r13          # nk
    movsd %xmm0, %xmm10       # alpha
    movsd %xmm1, %xmm11       # beta
    movq  %rcx, %r12          # C
    movq  %r8,  %rbx          # A
    movq  %r9,  %r10          # B

    # For each row i of C
    xorq  %r8, %r8            # i = 0
row_loop:
    cmpq  %r15, %r8
    jge   done

    # For each column j of C
    xorq  %r9, %r9            # j = 0
col_loop:
    cmpq  %r14, %r9
    jge   next_row

    # Compute sum = 0
    xorpd %xmm0, %xmm0        # sum = 0.0

    # For each k
    xorq  %r11, %r11          # k = 0
k_loop:
    cmpq  %r13, %r11
    jge   k_done

    # Load A[i][k] = A[i*nk + k]
    movq  %r8, %rcx
    imulq %r13, %rcx
    addq  %r11, %rcx
    movsd (%rbx,%rcx,8), %xmm1

    # Load B[k][j] = B[k*nj + j]
    movq  %r11, %rdx
    imulq %r14, %rdx
    addq  %r9, %rdx
    movsd (%r10,%rdx,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq  %r11
    jmp   k_loop

k_done:
    # sum *= alpha
    mulsd %xmm10, %xmm0

    # Load C[i][j] and add beta*C[i][j]
    movq  %r8, %rcx
    imulq %r14, %rcx
    addq  %r9, %rcx
    movsd (%r12,%rcx,8), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0

    # Store result
    movsd %xmm0, (%r12,%rcx,8)

    incq  %r9
    jmp   col_loop

next_row:
    incq  %r8
    jmp   row_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
