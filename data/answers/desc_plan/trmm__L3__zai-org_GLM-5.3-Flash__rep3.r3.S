#
# trmm(long m, long n, double alpha, const double *A, double *B)
#
# B := alpha * A^T * B, where A is m x m unit lower triangular (row-major)
# and B is m x n (row-major). In-place, no temporaries, no calls.
#
# result(i,j) = alpha * ( B(i,j) + sum_{k=i+1..m-1} A(k,i) * B(k,j) )
#             = alpha*B(i,j) + sum_{k=i+1..m-1} (alpha*A(k,i)) * B(k,j)
# For i ascending: scale row i of B by alpha, then add
# (alpha*A(k,i)) * row_k  for k > i.  Rows 0..i-1 are already final;
# rows i..m-1 still hold original values, so the in-place accumulation
# is safe.  The axpy scalar is alpha*A(k,i) (NOT plain A(k,i)) so that
# the sum term is scaled correctly.
#
# System V AMD64 args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B.
#

    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx                # rbx = m
    mov  %rsi, %rbp                # rbp = n
    mov  %rdx, %r12                # r12 = A
    mov  %rcx, %r13                # r13 = B

    # ymm0 = alpha broadcast (AVX1 memory form: store xmm0 and reload)
    push %rax
    vmovsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    pop  %rax

    mov  %rbp, %r9
    shl  $3, %r9                   # r9  = n*8 : B row stride in bytes
    mov  %rbx, %r11
    shl  $3, %r11                  # r11 = m*8 : A column stride in bytes

    xor  %r14, %r14                # r14 = i (output row index)
    mov  %r13, %r15                # r15 = start of row i of B

.Louter:
    # r8 = A(i+1, i) : first strictly-lower element of column i of A,
    # byte offset ((i+1)*m + i)*8 from A. For i = m-1 the k loop below
    # has zero iterations, so this pointer is never dereferenced.
    lea  1(%r14), %rax
    imul %r11, %rax
    lea  (%r12,%rax), %r8
    lea  (%r8,%r14,8), %r8

    # ---- step (a): scale row i of B by alpha ----
    xor  %r10, %r10                # r10 = byte offset within row
.Lscale64:
    lea  64(%r10), %rdx
    cmp  %r9, %rdx
    ja   .Lscale32
    vmulpd (%r15,%r10), %ymm0, %ymm1
    vmulpd 32(%r15,%r10), %ymm0, %ymm2
    vmovupd %ymm1, (%r15,%r10)
    vmovupd %ymm2, 32(%r15,%r10)
    mov  %rdx, %r10
    jmp  .Lscale64
.Lscale32:
    lea  32(%r10), %rdx
    cmp  %r9, %rdx
    ja   .LscaleTail
    vmulpd (%r15,%r10), %ymm0, %ymm1
    vmovupd %ymm1, (%r15,%r10)
    mov  %rdx, %r10
    jmp  .Lscale32
.LscaleTail:
    cmp  %r9, %r10
    jae  .LscaleDone
    vmulsd (%r15,%r10), %xmm0, %xmm1
    vmovsd %xmm1, (%r15,%r10)
    add  $8, %r10
    jmp  .LscaleTail
.LscaleDone:

    # ---- step (b): add (alpha*A(k,i)) * row_k to row i, k = i+1..m-1 ----
    mov  %rbx, %rcx
    sub  %r14, %rcx
    dec  %rcx                      # rcx = m - i - 1 (k iteration count)
    jz   .LnextI                   # covers i = m-1 and m = 1

    lea  (%r15,%r9), %rax          # rax = src row ptr, starts one row below
.Lkloop:
    # ymm5 = alpha * A(k,i) broadcast; xmm6 = same scalar (for the tail)
    vbroadcastsd (%r8), %ymm5      # ymm5 = A(k,i) in all lanes
    vmulpd %ymm0, %ymm5, %ymm5     # ymm5 = alpha * A(k,i) broadcast
    vmulsd %xmm5, %xmm0, %xmm6     # xmm6 = alpha * A(k,i)   (low lane = alpha)

    xor  %r10, %r10
.Laxpy64:
    lea  64(%r10), %rdx
    cmp  %r9, %rdx
    ja   .Laxpy32
    vmulpd (%rax,%r10), %ymm5, %ymm3
    vmulpd 32(%rax,%r10), %ymm5, %ymm4
    vmovupd (%r15,%r10), %ymm1
    vmovupd 32(%r15,%r10), %ymm2
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd %ymm1, (%r15,%r10)
    vmovupd %ymm2, 32(%r15,%r10)
    mov  %rdx, %r10
    jmp  .Laxpy64
.Laxpy32:
    lea  32(%r10), %rdx
    cmp  %r9, %rdx
    ja   .LaxpyTail
    vmulpd (%rax,%r10), %ymm5, %ymm3
    vmovupd (%r15,%r10), %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%r10)
    mov  %rdx, %r10
    jmp  .Laxpy32
.LaxpyTail:
    cmp  %r9, %r10
    jae  .LaxpyDone
    vmulsd (%rax,%r10), %xmm6, %xmm1
    vaddsd (%r15,%r10), %xmm1, %xmm1
    vmovsd %xmm1, (%r15,%r10)
    add  $8, %r10
    jmp  .LaxpyTail
.LaxpyDone:
    add  %r9, %rax                 # next B row down
    add  %r11, %r8                 # next element down column i of A
    dec  %rcx
    jnz  .Lkloop

.LnextI:
    add  %r9, %r15                 # advance to row i+1 of B
    inc  %r14
    cmp  %rbx, %r14
    jl   .Louter

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size trmm, .-trmm
