# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i*nj+j] = beta*C[i*nj+j] + sum_k alpha*A[i*nk+k]*B[k*nj+j]
#
# GNU assembler, AT&T syntax, System V AMD64.

    .text
    .globl gemm
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp              # restores 16-byte alignment; 2 spill slots

# Register assignment:
#   r14 : i loop counter (counts down from ni)
#   r15 : pointer to current row of C (row i)
#   rbx : pointer to current row of A (row i)
#   rbp : base pointer of B
#   r12 : pointer to current row of B (row k)
#   r13 : k loop byte offset (8*k)
#   rax : j loop byte offset (8*j)
#   r10 : 8*nj (byte bound of row, row stride of B and C)
#   r11 : 8*nk (byte bound of k loop, row stride of A)
#   rcx : vector j-loop byte bound = 8*(nj & ~3) = 32*floor(nj/4)
#   ymm0 : broadcast alpha
#   ymm1 : broadcast beta
#   ymm2 : broadcast of alpha * A[i][k]
#   ymm3, ymm4 : temporaries

    mov  %rcx, %r15             # C base pointer (rcx is about to be clobbered)
    mov  %rsi, %r10
    shl  $3, %r10               # r10 = 8*nj
    mov  %rdx, %r11
    shl  $3, %r11               # r11 = 8*nk
    and  $-4, %rsi              # nj & ~3 = number of doubles covered by 4-wide chunks
    mov  %rsi, %rcx
    shl  $3, %rcx               # rcx = 8*(nj & ~3) = 32*floor(nj/4) bytes  (FIXED: was shl $5)

    mov  %rdi, %r14             # i counter
    mov  %r8,  %rbx             # A row pointer
    mov  %r9,  %rbp             # B base pointer

    # Build broadcast constants once. Spill scalars, then broadcast.
    vmovsd %xmm0, (%rsp)        # save alpha
    vmovsd %xmm1, 8(%rsp)       # save beta
    vbroadcastsd (%rsp), %ymm0
    vbroadcastsd 8(%rsp), %ymm1

.Li_loop:
    # ---- Step A: scale row i of C by beta ----
    xor  %eax, %eax
.Lbeta_vec:
    cmp  %rcx, %rax
    jae  .Lbeta_tail
    vmovups (%r15,%rax), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovups %ymm3, (%r15,%rax)
    add  $32, %rax
    jmp  .Lbeta_vec
.Lbeta_tail:
    cmp  %r10, %rax
    jae  .Lbeta_done
    vmovsd (%r15,%rax), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%r15,%rax)
    add  $8, %rax
    jmp  .Lbeta_tail
.Lbeta_done:

    # ---- Step B: accumulate alpha * A[i][k] * B[k][j] over k ----
    mov  %rbp, %r12             # B row pointer reset to row 0
    xor  %r13d, %r13d           # byte offset 8*k
.Lk_loop:
    cmp  %r11, %r13
    jae  .Lk_done
    # ymm2 = broadcast(alpha * A[i][k])
    vbroadcastsd (%rbx,%r13), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2

    xor  %eax, %eax
.Lj_vec:
    cmp  %rcx, %rax
    jae  .Lj_tail
    vmovups (%r15,%rax), %ymm3             # C[i][j..j+3]
    vmulpd (%r12,%rax), %ymm2, %ymm4       # prod = alpha*A[i][k] * B[k][j..j+3]
    vaddpd %ymm4, %ymm3, %ymm3             # C + prod
    vmovups %ymm3, (%r15,%rax)
    add  $32, %rax
    jmp  .Lj_vec
.Lj_tail:
    cmp  %r10, %rax
    jae  .Lj_done
    vmovsd (%r15,%rax), %xmm3              # C[i][j]
    vmulsd (%r12,%rax), %xmm2, %xmm4       # prod = alpha*A[i][k] * B[k][j]  (FIXED operand order)
    vaddsd %xmm4, %xmm3, %xmm3             # C[i][j] + prod
    vmovsd %xmm3, (%r15,%rax)
    add  $8, %rax
    jmp  .Lj_tail
.Lj_done:
    add  $8, %r13                          # next k
    add  %r10, %r12                        # advance B row pointer (stride 8*nj)
    jmp  .Lk_loop
.Lk_done:
    add  %r11, %rbx                        # advance A row pointer (stride 8*nk)
    add  %r10, %r15                        # advance C row pointer (stride 8*nj)
    dec  %r14
    jnz  .Li_loop

    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
