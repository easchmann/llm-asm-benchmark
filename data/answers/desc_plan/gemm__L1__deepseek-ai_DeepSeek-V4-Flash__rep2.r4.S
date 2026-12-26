    .text
    .globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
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
    # Save callee-saved registers
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Store loop bounds in callee-saved registers
    mov    %rdi, %r12          # r12 = ni
    mov    %rsi, %r13          # r13 = nj
    mov    %rdx, %r14          # r14 = nk

    # Precompute strides (in bytes)
    imul   $8, %r13, %r10      # r10 = C_row_stride = nj * 8
    imul   $8, %r14, %r11      # r11 = A_row_stride = nk * 8

    # i = 0
    xor    %rbx, %rbx          # rbx = i

.Li_loop:
    cmp    %r12, %rbx
    jge    .Ldone

    # Compute C row pointer: C + i * nj * 8
    mov    %rbx, %rax
    imul   %r10, %rax
    lea    (%rcx,%rax), %rbp   # rbp = C + i*nj*8

    # Compute A row pointer: A + i * nk * 8
    mov    %rbx, %rax
    imul   %r11, %rax
    lea    (%r8,%rax), %r15    # r15 = A + i*nk*8

    # Step 1: C[i][j] *= beta  for all j
    xor    %rdx, %rdx          # j = 0
.Lbeta_j:
    cmp    %r13, %rdx
    jge    .Lbeta_end
    movsd  (%rbp,%rdx,8), %xmm2
    mulsd  %xmm1, %xmm2        # beta * C[i][j]
    movsd  %xmm2, (%rbp,%rdx,8)
    inc    %rdx
    jmp    .Lbeta_j
.Lbeta_end:

    # Step 2: for k in 0..nk-1
    xor    %rsi, %rsi          # k = 0
.Lk_loop:
    cmp    %r14, %rsi
    jge    .Lk_done

    # scalar = alpha * A[i][k]
    movsd  (%r15,%rsi,8), %xmm2
    mulsd  %xmm0, %xmm2        # xmm2 = alpha * A[i][k]

    # Compute B row pointer: B + k * nj * 8
    mov    %rsi, %rax
    imul   %r13, %rax
    lea    (%r9,%rax,8), %rdi  # rdi = B + k*nj*8

    # j loop for this k
    xor    %rdx, %rdx          # j = 0
.Lj_loop:
    cmp    %r13, %rdx
    jge    .Lj_done

    # Load B[k][j]
    movsd  (%rdi,%rdx,8), %xmm3
    mulsd  %xmm2, %xmm3        # alpha * A[i][k] * B[k][j]

    # Load C[i][j], add, store
    movsd  (%rbp,%rdx,8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%rbp,%rdx,8)

    inc    %rdx
    jmp    .Lj_loop
.Lj_done:

    inc    %rsi
    jmp    .Lk_loop
.Lk_done:

    inc    %rbx
    jmp    .Li_loop

.Ldone:
    # Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
