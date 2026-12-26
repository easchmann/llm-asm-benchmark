# void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp)
#
# for (long j = 0; j < n; j++)  y[j] = 0.0;
# for (long i = 0; i < m; i++) {
#     tmp[i] = 0.0;
#     for (long j = 0; j < n; j++) tmp[i] += A[i*n+j] * x[j];
#     for (long j = 0; j < n; j++) y[j]    += A[i*n+j] * tmp[i];
# }
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, SSE2 only.

    .text
    .globl atax
    .type  atax, @function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    xorps   %xmm0, %xmm0                # zero vector

    # r11 = 8*n (byte length of one row of A / of y)
    mov     %rsi, %r11
    shl     $3, %r11
    # rsi = even-pair byte bound: 8 * (n & ~1)
    mov     %r11, %rsi
    and     $-16, %rsi

    # ---------------- zero y[0..n-1] ----------------
    xor     %rax, %rax                  # rax = byte offset j
    mov     %r11, %r10
    and     $-16, %r10                  # r10 = even-pair byte bound
.Lzvec:
    cmp     %r10, %rax
    jae     .Lztail
    movups  %xmm0, (%r8,%rax)           # y[j], y[j+1] = 0
    add     $16, %rax
    jmp     .Lzvec
.Lztail:
    cmp     %r11, %rax
    jae     .Lzdone
    movsd   %xmm0, (%r8,%rax)           # y[j] = 0
    add     $8, %rax
    jmp     .Lztail
.Lzdone:

    mov     %rdx, %r10                  # r10 = current row pointer A + i*n
    test    %rdi, %rdi
    je      .Ldone

.Louter:
    # ---------------- tmp[i] = dot(A_row, x) ----------------
    # xmm1 accumulates {sum over even j, sum over odd j}
    xorps   %xmm1, %xmm1                # accumulator, both lanes = 0
    xor     %rax, %rax                  # rax = byte offset j
.Ldvec:
    cmp     %rsi, %rax
    jae     .Ldtail
    movupd  (%r10,%rax), %xmm2          # A[i][j], A[i][j+1]
    movupd  (%rcx,%rax), %xmm3          # x[j], x[j+1]
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm1
    add     $16, %rax
    jmp     .Ldvec
.Ldtail:
    cmp     %r11, %rax
    jae     .Lred
    movsd   (%r10,%rax), %xmm2          # A[i][j]
    mulsd   (%rcx,%rax), %xmm2          # * x[j]
    addsd   %xmm2, %xmm1
    add     $8, %rax
    jmp     .Ldtail
.Lred:
    # horizontal reduction: low lane = lane0 + lane1
    # (high lane is 0 here unless filled by the vector loop, in which
    #  case it is the odd-j partial sum and must be added)
    movapd  %xmm1, %xmm2                # save {lo, hi}
    unpckhpd %xmm1, %xmm1               # xmm1 = {hi, hi}
    addsd   %xmm2, %xmm1                # low = lo + hi  (full dot product)
    movsd   %xmm1, (%r9)                # tmp[i] = dot product
    unpcklpd %xmm1, %xmm1               # xmm1 = { tmp[i], tmp[i] }

    # ---------------- y[j] += A[i][j] * tmp[i] ----------------
    xor     %rax, %rax
.Lyvec:
    cmp     %rsi, %rax
    jae     .Lytail
    movupd  (%r10,%rax), %xmm2          # A[i][j], A[i][j+1]
    mulpd   %xmm1, %xmm2                # * tmp[i]
    movupd  (%r8,%rax), %xmm3           # y[j], y[j+1]
    addpd   %xmm2, %xmm3
    movupd  %xmm3, (%r8,%rax)
    add     $16, %rax
    jmp     .Lyvec
.Lytail:
    cmp     %r11, %rax
    jae     .Lydone
    movsd   (%r10,%rax), %xmm2          # A[i][j]
    mulsd   %xmm1, %xmm2                # * tmp[i]
    movsd   (%r8,%rax), %xmm3           # y[j]
    addsd   %xmm2, %xmm3                # y[j] += ...
    movsd   %xmm3, (%r8,%rax)
    add     $8, %rax
    jmp     .Lytail
.Lydone:
    add     %r11, %r10                  # advance row pointer by 8*n
    add     $8, %r9                     # advance tmp pointer
    dec     %rdi
    jnz     .Louter
.Ldone:
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
