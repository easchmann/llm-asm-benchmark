# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = beta*C + alpha * A * B
# A: ni x nk, B: nk x nj, C: ni x nj, row-major.
#
# Registers on entry (SysV):
#   %rdi = ni, %rsi = nj, %rdx = nk, %xmm0 = alpha, %xmm1 = beta,
#   %rcx = C,  %r8 = A,     %r9  = B
#
# Strategy: for every row of C, walk the row in blocks of 4 columns.
# For a 4-column block, accumulate 4 width-4 ymm accumulators over k,
# using a broadcast of A[i][k] times B[k][j..j+3].  Leftover columns
# are handled one at a time with scalar xmm arithmetic.

    .text
    .globl gemm
    .p2align 4
    .type gemm, @function
gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    vmovsd %xmm0, (%rsp)            # save alpha
    vmovsd %xmm1, 8(%rsp)           # save beta
    vbroadcastsd (%rsp), %ymm15     # ymm15 = alpha broadcast
    vbroadcastsd 8(%rsp), %ymm14    # ymm14 = beta  broadcast

    mov  %rsi, %rbp
    shl  $3, %rbp                   # %rbp = nj * 8   (B/C row stride in bytes)
    mov  %rdx, %rbx                 # %rbx = nk
    mov  %r8,  %r12                 # %r12 = rowA (current row of A)
    mov  %rcx, %r13                 # %r13 = rowC (current row of C)
                                    # %rdi = ni, used as row counter

.Lrow_loop:
    mov %r13, %r14                  # %r14 = running pointer inside C row
    lea (%r13, %rbp), %r15          # %r15 = end of C row

.Lcol_loop:
    mov %r15, %rax
    sub %r14, %rax                  # bytes left in this C row
    cmp $32, %rax
    jb  .Lscalar                    # fewer than 4 columns left -> scalar

    # ---------------- 4-column block ----------------
    vpxor %ymm0, %ymm0, %ymm0       # acc col j+0
    vpxor %ymm1, %ymm1, %ymm1       # acc col j+1
    vpxor %ymm2, %ymm2, %ymm2       # acc col j+2
    vpxor %ymm3, %ymm3, %ymm3       # acc col j+3

    mov %r14, %rax
    sub %r13, %rax                  # byte offset of column j within the row
    add %r9,  %rax
    mov %rax, %r10                  # %r10 = B + j   (column block base in B)
    mov %r12, %rsi                  # %rsi = &A[i][0]
    mov %rbx, %rcx
    and $1, %rcx                    # nk parity
    je  .Lkmain

.Lkodd:                             # one lone k iteration
    vbroadcastsd (%rsi), %ymm4      # broadcast A[i][k]
    vmulpd  (%r10),    %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  8(%r10),   %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  16(%r10),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  24(%r10),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add $8, %rsi
    add %rbp, %r10

.Lkmain:
    mov %rbx, %rdx
    shr $1, %rdx                    # number of 2*k steps
    je  .Lkdone

    .p2align 4
.Lkpair:                            # two k values per iteration
    vbroadcastsd (%rsi), %ymm4
    vmulpd  (%r10),    %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  8(%r10),   %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  16(%r10),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  24(%r10),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    vbroadcastsd 8(%rsi), %ymm4
    lea (%r10, %rbp), %rax          # next B row
    vmulpd  (%rax),    %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  8(%rax),   %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  16(%rax),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  24(%rax),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    lea (%rax, %rbp), %r10          # advance B two rows
    add $16, %rsi                   # advance A two elements
    sub $1, %rdx
    jne .Lkpair

.Lkdone:
    vmulpd %ymm15, %ymm0, %ymm0     # alpha * acc
    vmulpd (%r14), %ymm14, %ymm5    # beta * C[j..j+3]
    vaddpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)
    add $32, %r14
    jmp .Lcol_loop

    # ---------------- leftover single columns ----------------
.Lscalar:
    test %rax, %rax
    je  .Lnext_row

    mov %r14, %rax
    sub %r13, %rax                  # column byte offset j*8
    add %r9,  %rax
    mov %rax, %r10                  # %r10 = B + j
    mov %r12, %rsi                  # %rsi = &A[i][0]
    vpxor %xmm5, %xmm5, %xmm5       # scalar accumulator
    mov %rbx, %rdx

.Lkscal:
    vmovsd (%rsi), %xmm4            # A[i][k]
    vmulsd (%r10), %xmm4, %xmm4     # A[i][k] * B[k][j]
    vaddsd %xmm4, %xmm5, %xmm5
    add $8, %rsi
    add %rbp, %r10
    sub $1, %rdx
    jne .Lkscal

    vmulsd %xmm15, %xmm5, %xmm5     # alpha * sum
    vmulsd (%r14), %xmm14, %xmm6    # beta * C[i][j]
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%r14)
    add $8, %r14
    jmp .Lcol_loop

.Lnext_row:
    lea (%r12, %rbx, 8), %r12       # rowA += nk*8
    add %rbp, %r13                  # rowC += nj*8
    sub $1, %rdi
    jne .Lrow_loop

    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size gemm, .-gemm
