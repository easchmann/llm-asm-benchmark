    .text
    .globl gemm
    .type  gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 args:
#   rdi = ni, rsi = nj, rdx = nk,
#   xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Computes C = alpha*A*B + beta*C, row-major, scalar k-accumulation
# per output element (naive i,j,k triple loop, AVX scalar double ops).

gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    # ---- set up persistent state ----
    mov  %rsi, %rbx            # rbx = nj (row stride of B / row width of C)
    mov  %rdi, %r15            # r15 = ni (row counter)
    mov  %r8,  %r13            # r13 = start of current A row (advances per row)
    mov  %r9,  %r14            # r14 = B base pointer
    mov  %rcx, %r12            # r12 = current C element pointer
    mov  %rdx, %rax
    mov  %rax, (%rsp)          # [rsp]   = nk
    imul %rbx, %rax            # nk * nj
    shl  $3, %rax              # * 8 bytes
    mov  %rax, 8(%rsp)         # [rsp+8] = nk*nj*8 (total B advance per column's k loop)

    # ---- loop over rows of A / C ----
.Li_loop:
    mov  %r14, %r10            # r10 = B column pointer (column j)
    mov  %rbx, %r11            # r11 = j counter = nj

    # ---- loop over columns j of C row / B ----
.Lj_loop:
    mov  %r13, %rax            # rax = A row pointer (element k)
    mov  (%rsp), %rbp          # rbp = k counter = nk
    vxorpd %xmm2, %xmm2, %xmm2 # xmm2 = accumulator = 0.0

    # ---- dot product of A row and B column ----
.Lk_loop:
    vmovsd (%rax), %xmm3       # A[i][k]
    vmovsd (%r10), %xmm4       # B[k][j]
    vmulsd %xmm4, %xmm3, %xmm3 # xmm3 = A[i][k] * B[k][j]
    vaddsd %xmm3, %xmm2, %xmm2 # acc += product
    add  $8, %rax              # next k in A row
    lea  (%r10,%rbx,8), %r10   # next k in B column (advance one B row)
    dec  %rbp
    jnz  .Lk_loop

    # ---- C[i][j] = alpha*acc + beta*C[i][j] ----
    vmulsd %xmm0, %xmm2, %xmm2 # acc * alpha
    vmovsd (%r12), %xmm3       # C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3 # beta * C[i][j]
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r12)       # store result
    add  $8, %r12              # next C element

    # rewind B pointer to this column's base, then step to next column
    sub  8(%rsp), %r10
    add  $8, %r10
    dec  %r11
    jnz  .Lj_loop

    # advance A row pointer to next row (add nk doubles)
    mov  (%rsp), %rbp
    shl  $3, %rbp
    add  %rbp, %r13
    dec  %r15
    jnz  .Li_loop

    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
