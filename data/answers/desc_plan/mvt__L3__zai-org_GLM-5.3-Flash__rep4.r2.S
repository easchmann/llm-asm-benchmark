# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Kernel 1: x1[i] += sum_j A[i*n+j] * y_1[j]     (dot product of row i of A with y_1)
# Kernel 2: x2[i] += sum_j A[j*n+i] * y_2[j]     (A^T * y_2, implemented as a saxpy
#                                                 over each row of A accumulating into x2)
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (VEX 256-bit) only,
# plus scalar double ops under VEX. No AVX-512, no calls.
#
# Register mapping (SysV in -> callee-saved):
#   rbx <- y_1 (rcx)
#   r12 <- n   (rdi)
#   r13 <- A   (r9)
#   r14 <- x1  (rsi)
#   r15 <- x2  (rdx)
#   r8  stays y_2 (read once per K2 outer iteration)
# Volatile scratch:
#   rax = current row pointer    rsi = K1 outer counter i
#   rdx = K2 outer counter j     rcx = inner counters
#   r10 = limit = n & ~3 (multiple-of-4 element count for the vector loops)
# Vector regs:
#   ymm0 = broadcast y2[j] (K2), ymm1 = accumulator / x2 vector,
#   ymm2, ymm3 = loaded A row / y1 row.

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r12              # r12 = n
    mov     %rcx, %rbx              # rbx = y_1
    mov     %r9,  %r13              # r13 = A
    mov     %rsi, %r14              # r14 = x1
    mov     %rdx, %r15              # r15 = x2

    mov     %r12, %r10
    and     $-4, %r10               # r10 = n & ~3  (vector-loop element limit)

# ---------------- K1: x1[i] += sum_j A[i][j] * y1[j] ----------------
    mov     %r13, %rax              # rax = current row start (A + i*n*8)
    xor     %esi, %esi              # i = 0
.Lk1_outer:
    vpxor   %ymm1, %ymm1, %ymm1     # ymm1 = vector accumulator = 0
                                    # (NOTE: full 256-bit zero; a VEX.128 vpxor
                                    #  would leave the upper half as garbage and
                                    #  corrupt elements p2/p3 of the sum)
    vpxor   %xmm4, %xmm4, %xmm4     # xmm4 = scalar tail accumulator = 0
    xor     %ecx, %ecx              # j = 0

.Lk1_vec:
    cmp     %r10, %rcx
    jae     .Lk1_tail
    vmovupd (%rax,%rcx,8), %ymm2    # A[i][j .. j+3]
    vmovupd (%rbx,%rcx,8), %ymm3    # y1[j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm2     # A * y1
    vaddpd  %ymm2, %ymm1, %ymm1     # acc += A * y1
    add     $4, %rcx
    jmp     .Lk1_vec

.Lk1_tail:
    cmp     %r12, %rcx
    jae     .Lk1_reduce
    vmovsd  (%rax,%rcx,8), %xmm2    # A[i][j]
    vmulsd  (%rbx,%rcx,8), %xmm2, %xmm2   # * y1[j]
    vaddsd  %xmm2, %xmm4, %xmm4     # tail acc += product
    inc     %rcx
    jmp     .Lk1_tail

.Lk1_reduce:
    vhaddpd %ymm1, %ymm1, %ymm1     # lane0 = p0+p1, lane1 = p2+p3
    vpermilpd $1, %xmm1, %xmm5      # xmm5 = p2+p3
    vaddsd  %xmm5, %xmm1, %xmm1     # xmm1 = p0+p1+p2+p3
    vaddsd  %xmm4, %xmm1, %xmm1     # add scalar tail part
    vaddsd  (%r14,%rsi,8), %xmm1, %xmm1   # add x1[i] (read-modify-write)
    vmovsd  %xmm1, (%r14,%rsi,8)    # store x1[i]

    lea     (%rax,%r12,8), %rax     # advance to next row: rax += n*8
    inc     %rsi
    cmp     %r12, %rsi
    jb      .Lk1_outer

# ---------------- K2: x2[i] += sum_j A[j][i] * y2[j] ----------------
# One outer iteration per row j of A: x2[0..n-1] += y2[j] * Arow_j.
    mov     %r13, %rax              # rax = current row start (A + j*n*8)
    xor     %edx, %edx              # j = 0
.Lk2_outer:
    vbroadcastsd (%r8,%rdx,8), %ymm0      # ymm0 = y2[j] in all lanes
    xor     %ecx, %ecx              # i = 0

.Lk2_vec:
    cmp     %r10, %rcx
    jae     .Lk2_tail
    vmovupd (%r15,%rcx,8), %ymm1    # x2[i .. i+3]  (full 256-bit load; upper
                                    #  half is written, so no zero residue issue)
    vmovupd (%rax,%rcx,8), %ymm2    # A[j][i .. i+3]
    vmulpd  %ymm0, %ymm2, %ymm3     # y2[j] * A
    vaddpd  %ymm3, %ymm1, %ymm1     # x2vec += product
    vmovupd %ymm1, (%r15,%rcx,8)    # store x2[i .. i+3]
    add     $4, %rcx
    jmp     .Lk2_vec

.Lk2_tail:
    cmp     %r12, %rcx
    jae     .Lk2_next
    vmovsd  (%rax,%rcx,8), %xmm3    # A[j][i]
    vmulsd  %xmm3, %xmm0, %xmm2     # xmm2 = y2[j] * A[j][i] (low lane of ymm0 = t)
    vmovsd  (%r15,%rcx,8), %xmm1    # x2[i]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rcx,8)    # store x2[i]
    inc     %rcx
    jmp     .Lk2_tail

.Lk2_next:
    lea     (%rax,%r12,8), %rax     # advance to next row: rax += n*8
    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lk2_outer

    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   mvt, .-mvt
