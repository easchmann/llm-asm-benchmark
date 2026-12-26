# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes y = A^T * (A * x):
#   phase 1: tmp[i]     = sum_j A[i*n+j] * x[j]     (row dot products)
#   phase 2: y (n doubles) zeroed
#   phase 3: y[j]      += tmp[i] * A[i*n+j]         (broadcast tmp[i] over row i)
#
# GNU assembler, AT&T syntax, System V AMD64, SSE2 only (no AVX-512, no calls).
#
# Register usage:
#   rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp (argument registers)
#   r12 = m (callee-saved), r13 = row pointer A + i*n (callee-saved)
#   r10 = i, r11 = j, rax = even limit, xmm0..xmm2 = data

    .text
    .globl atax
    .type atax, @function
atax:
    push %r12
    push %r13
    mov  %rdi, %r12                 # r12 = m

/* ---------- Phase 1: tmp[i] = dot(A row i, x) ---------- */
    xor  %r10d, %r10d               # i = 0
.Lrow1:
    mov  %r10, %r13
    imul %rsi, %r13                 # i * n
    shl  $3, %r13
    add  %rdx, %r13                 # r13 = &A[i*n + 0]
    pxor %xmm0, %xmm0               # accumulator
    mov  %rsi, %rax
    and  $-2, %rax                  # largest even j (vector part limit)
    xor  %r11d, %r11d               # j = 0
.Lv1:
    cmp  %rax, %r11
    jae  .Lt1
    movupd (%r13,%r11,8), %xmm1     # A[i][j..j+1]
    movupd (%rcx,%r11,8), %xmm2     # x[j..j+1]
    mulpd  %xmm2, %xmm1
    addpd  %xmm1, %xmm0
    add  $2, %r11
    jmp  .Lv1
.Lt1:
    cmp  %rsi, %r11                 # scalar tail (odd n)
    jae  .Ld1
    movsd (%r13,%r11,8), %xmm1
    mulsd (%rcx,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    inc  %r11
    jmp  .Lt1
.Ld1:
    movaps %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1           # xmm1 = {xmm0.hi, xmm0.hi}
    addsd  %xmm0, %xmm1             # low = lo + hi (horizontal sum)
    movsd  %xmm1, (%r9,%r10,8)      # tmp[i]
    inc  %r10
    cmp  %r12, %r10
    jb   .Lrow1

/* ---------- Phase 2: zero y (n doubles) ---------- */
    pxor %xmm0, %xmm0
    mov  %rsi, %rax
    and  $-2, %rax
    xor  %r11d, %r11d
.Lzv:
    cmp  %rax, %r11
    jae  .Lzt
    movups %xmm0, (%r8,%r11,8)      # two zeros at a time
    add  $2, %r11
    jmp  .Lzv
.Lzt:
    cmp  %rsi, %r11
    jae  .Lzdone
    movsd %xmm0, (%r8,%r11,8)       # one zero
    inc  %r11
    jmp  .Lzt
.Lzdone:

/* ---------- Phase 3: y[j] += tmp[i] * A[i*n+j] ---------- */
    xor  %r10d, %r10d               # i = 0
.Lrow2:
    mov  %r10, %r13
    imul %rsi, %r13
    shl  $3, %r13
    add  %rdx, %r13                 # r13 = &A[i*n + 0]
    movsd (%r9,%r10,8), %xmm2       # b = tmp[i]
    unpcklpd %xmm2, %xmm2           # broadcast b to both lanes
    mov  %rsi, %rax
    and  $-2, %rax                  # largest even j
    xor  %r11d, %r11d               # j = 0
.Lv2:
    cmp  %rax, %r11
    jae  .Lt2
    movupd (%r8,%r11,8), %xmm0      # y[j..j+1]
    movupd (%r13,%r11,8), %xmm1     # A[i][j..j+1]
    mulpd  %xmm2, %xmm1             # b * A[i][j..j+1]
    addpd  %xmm1, %xmm0
    movups %xmm0, (%r8,%r11,8)
    add  $2, %r11
    jmp  .Lv2
.Lt2:
    cmp  %rsi, %r11                 # scalar tail (odd n)
    jae  .Lnext2
    movsd (%r13,%r11,8), %xmm0
    mulsd %xmm2, %xmm0
    addsd (%r8,%r11,8), %xmm0
    movsd %xmm0, (%r8,%r11,8)
    inc  %r11
    jmp  .Lt2
.Lnext2:
    inc  %r10
    cmp  %r12, %r10
    jb   .Lrow2

    pop  %r13
    pop  %r12
    ret
    .size atax, .-atax
