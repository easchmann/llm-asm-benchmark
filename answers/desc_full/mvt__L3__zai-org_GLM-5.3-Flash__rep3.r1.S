# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Part 1: x1[i] += sum_j A[i*n + j]   * y_1[j]   (row-wise dot products)
# Part 2: x2[i] += sum_j A[j*n + i]   * y_2[j]   (performed as, for each j:
#          x2[i] += A[j*n + i] * y_2[j] for all i, i.e. an axpy over row j)
#
# Arguments:
#   %rdi = n      %rsi = x1     %rdx = x2
#   %rcx = y_1    %r8  = y_2    %r9  = A
#
# Internals:
#   %r12 = outer index (i / j)      %r13 = current row pointer
#   %r14 = vector loop limit        %rbx = inner loop counter
#   %ymm0/%ymm2 accumulators        %ymm1 = loaded operands / broadcast

    .text
    .p2align 4
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

# ------------------------------------------------------------------
# Part 1: x1[i] += dot(row i of A, y_1)
# ------------------------------------------------------------------
    xor     %r12d, %r12d            # i = 0
    mov     %r9,  %r13              # r13 = row pointer (A + i*n)

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    xor     %ebx, %ebx              # j = 0
    mov     %rdi, %r14
    and     $-4,  %r14              # r14 = n - (n mod 4)

.Ldot_vec:
    cmp     %r14, %rbx
    jae     .Ldot_tail
    vmovupd (%r13,%rbx,8), %ymm1    # A[i*n + j .. j+3]
    vmulpd  (%rcx,%rbx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4,   %rbx
    jmp     .Ldot_vec

.Ldot_tail:
    vxorpd  %xmm2, %xmm2, %xmm2     # scalar accumulator = 0
.Ldot_scal:
    cmp     %rdi, %rbx
    jae     .Ldot_hsum
    vmovsd  (%r13,%rbx,8), %xmm1
    vmulsd  (%rcx,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    inc     %rbx
    jmp     .Ldot_scal

.Ldot_hsum:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high two partial sums
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [p0+p2, p1+p3]
    vaddsd  %xmm2, %xmm0, %xmm0     # include scalar tail partial sum (lane 0)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 lane 0 = total dot product
    vaddsd  (%rsi,%r12,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r12,8)    # x1[i] += dot

    lea     (%r13,%rdi,8), %r13     # advance row pointer by n doubles
    inc     %r12
    cmp     %rdi, %r12
    jb      .Lrow_loop

# ------------------------------------------------------------------
# Part 2: x2[i] += sum_j A[j*n + i] * y_2[j]
# Handled "column-wise" free of strided access: for each j, do
#   x2[i] += A[j*n + i] * y_2[j]  for i = 0..n-1
# (both A row j and x2 are then accessed contiguously)
# ------------------------------------------------------------------
    mov     %r9,  %r13              # r13 = row pointer (A + j*n)
    xor     %r12d, %r12d            # j = 0

.Lcol_loop:
    vbroadcastsd (%r8,%r12,8), %ymm1   # ymm1 = y_2[j] in all lanes
    xor     %ebx, %ebx              # i = 0
    mov     %rdi, %r14
    and     $-4,  %r14              # r14 = n - (n mod 4)

.Laxpy_vec:
    cmp     %r14, %rbx
    jae     .Laxpy_tail
    vmovupd (%r13,%rbx,8), %ymm2    # A[j*n + i .. i+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rbx,8)    # x2[i .. i+3] += A[j,i..i+3] * y_2[j]
    add     $4,   %rbx
    jmp     .Laxpy_vec

.Laxpy_tail:
.Laxpy_scal:
    cmp     %rdi, %rbx
    jae     .Laxpy_done
    vmovsd  (%r13,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rbx,8)
    inc     %rbx
    jmp     .Laxpy_scal

.Laxpy_done:
    lea     (%r13,%rdi,8), %r13     # advance row pointer by n doubles
    inc     %r12
    cmp     %rdi, %r12
    jb      .Lcol_loop

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret

    .size   mvt, .-mvt
