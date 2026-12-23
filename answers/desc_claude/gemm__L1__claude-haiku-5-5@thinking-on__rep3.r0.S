    .text
    .globl gemm
    .type  gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B
#
# Register use:
#   rbx = i            r10 = ni
#   r11 = nj           r12 = nk
#   r13 = pointer to current row of C
#   r14 = pointer to current row of A
#   r15 = B base
#   rax = k            r9  = j
#   rdi = pointer to current row of B (B + k*nj)
#   xmm0 = alpha       xmm1 = beta
#   xmm2 = alpha*A[i][k]
#   xmm3, xmm4 = scratch

gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r10            # ni
    movq  %rsi, %r11            # nj
    movq  %rdx, %r12            # nk
    movq  %rcx, %r13            # C (row pointer, starts at row 0)
    movq  %r8,  %r14            # A (row pointer, starts at row 0)
    movq  %r9,  %r15            # B base

    xorq  %rbx, %rbx            # i = 0

.Li_loop:
    cmpq  %r10, %rbx
    jge   .Li_done

    # ---- C[i][j] *= beta for all j ----
    xorq  %r9, %r9              # j = 0
.Lbeta_loop:
    cmpq  %r11, %r9
    jge   .Lbeta_done
    movsd (%r13,%r9,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%r13,%r9,8)
    incq  %r9
    jmp   .Lbeta_loop
.Lbeta_done:

    # ---- for k: C[i][j] += (alpha*A[i][k]) * B[k][j] ----
    xorq  %rax, %rax            # k = 0
.Lk_loop:
    cmpq  %r12, %rax
    jge   .Lk_done

    movsd (%r14,%rax,8), %xmm2  # A[i][k]
    mulsd %xmm0, %xmm2          # xmm2 = alpha * A[i][k]

    movq  %rax, %rdi            # rdi = B + k*nj*8
    imulq %r11, %rdi
    shlq  $3, %rdi
    addq  %r15, %rdi

    xorq  %r9, %r9              # j = 0
.Lj_loop:
    cmpq  %r11, %r9
    jge   .Lj_done
    movsd (%rdi,%r9,8), %xmm3   # B[k][j]
    mulsd %xmm2, %xmm3          # alpha*A[i][k]*B[k][j]
    movsd (%r13,%r9,8), %xmm4   # C[i][j]
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r13,%r9,8)
    incq  %r9
    jmp   .Lj_loop
.Lj_done:

    incq  %rax
    jmp   .Lk_loop
.Lk_done:

    # advance C row pointer by nj*8 bytes
    movq  %r11, %rax
    shlq  $3, %rax
    addq  %rax, %r13

    # advance A row pointer by nk*8 bytes
    movq  %r12, %rax
    shlq  $3, %rax
    addq  %rax, %r14

    incq  %rbx
    jmp   .Li_loop

.Li_done:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
