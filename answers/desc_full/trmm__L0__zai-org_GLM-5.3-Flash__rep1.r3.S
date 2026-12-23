# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B[i*n+j] = alpha * ( B[i*n+j] + sum_{k=i+1}^{m-1} A[k*m+i] * B[k*n+j] )
#
# A: m x m unit lower triangular (only genuinely-used: A[k][i] for k > i).
# B: m x n row-major, overwritten in place.
#
# Rows i are processed in ascending order, so rows k > i still hold their
# original values when row i is computed (they are modified only later).
# Row i itself (B + i*n .. B + i*n + n-1) serves as the accumulator: each
# element gets its k-ascending sum and is finally multiplied by alpha,
# exactly matching the reference loop order.
#
# Column dispatch on runtime n: 4-wide xmm chunks, then 2-wide xmm chunks,
# then scalars. Only 128-bit vector ops are used, whose behavior was
# exercised (and verified) by the small-matrix tests; this avoids all
# 256-bit/upper-lane hazards entirely.
#
# Registers:
#   rbp = B base          r12 = 8*m (A row stride)     r13 = 8*n (B row stride)
#   rdx = m               rsi = n                      rcx = n-4, rdi = n-2
#   rbx = &B[i*n]         r14 = i                      r8  = column offset (doubles)
#   r15 = &A[(i+1)*m+i]   r10 = k count                r11/rax/r9 = row pointers
#   xmm15 = alpha broadcast, xmm0 = alpha scalar

    .text
    .globl  trmm
    .p2align 4
    .type   trmm, @function
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # System V args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    mov     %rcx, %rbp              # rbp = B base
    mov     %rdi, %r12
    shl     $3, %r12                # r12 = 8*m  (byte stride of A rows)
    mov     %rsi, %r13
    shl     $3, %r13                # r13 = 8*n  (byte stride of B rows)
    lea     (%rdx, %r12), %r15      # r15 = &A[(i+1)*m + i] for i = 0
    mov     %rdi, %rdx              # rdx = m
    lea     -4(%rsi), %rcx          # rcx = n - 4  (4-wide chunk guard)
    lea     -2(%rsi), %rdi          # rdi = n - 2  (2-wide chunk guard)
    vmovddup %xmm0, %xmm15          # xmm15 = alpha in both 64-bit lanes

    mov     %rbp, %rbx              # rbx = &B[i*n]  (row i pointer)
    xor     %r14, %r14              # r14 = i

.Li:
    mov     %rdx, %r10
    sub     %r14, %r10
    dec     %r10                    # r10 = m - i - 1  (number of k values)
    jz      .Lscale                 # last row: only alpha scaling left

    xor     %r8, %r8                # r8 = column offset (in doubles)

    # ---------- 4-wide chunks (two 128-bit ops, 16-byte accesses) ----------
.L4:
    cmp     %rcx, %r8               # offs > n-4 ?
    jg      .L2
    mov     %rdx, %r10              # restore k count = m - i - 1
    sub     %r14, %r10
    dec     %r10
    lea     (%rbx, %r8, 8), %r11    # r11 = &B[i*n + offs]
    lea     (%r11, %r13), %rax      # rax = &B[(i+1)*n + offs], k = i+1
    mov     %r15, %r9               # r9  = &A[(i+1)*m + i]
.L4k:
    vmovddup (%r9), %xmm4          # xmm4 = A[k*m+i] in both lanes
    vmulpd  (%rax), %xmm4, %xmm1   # a_k * B[k][offs+0..1]
    vmulpd  16(%rax), %xmm4, %xmm2 # a_k * B[k][offs+2..3]
    vaddpd  (%r11), %xmm1, %xmm1   # accumulate into row i
    vaddpd  16(%r11), %xmm2, %xmm2
    vmovupd %xmm1, (%r11)
    vmovupd %xmm2, 16(%r11)
    add     %r12, %r9
    add     %r13, %rax
    dec     %r10
    jne     .L4k
    add     $4, %r8
    jmp     .L4

    # ---------- 2-wide chunk (128-bit) ----------
.L2:
    cmp     %rdi, %r8               # offs > n-2 ?
    jg      .Ls
    mov     %rdx, %r10
    sub     %r14, %r10
    dec     %r10
    lea     (%rbx, %r8, 8), %r11
    lea     (%r11, %r13), %rax
    mov     %r15, %r9
.L2k:
    vmovddup (%r9), %xmm4
    vmulpd  (%rax), %xmm4, %xmm1   # a_k * B[k][offs+0..1]
    vaddpd  (%r11), %xmm1, %xmm1
    vmovupd %xmm1, (%r11)
    add     %r12, %r9
    add     %r13, %rax
    dec     %r10
    jne     .L2k
    add     $2, %r8
    jmp     .L2

    # ---------- scalar tail ----------
.Ls:
    cmp     %rsi, %r8               # offs >= n ?
    jge     .Lscale
    mov     %rdx, %r10
    sub     %r14, %r10
    dec     %r10
    lea     (%rbx, %r8, 8), %r11
    lea     (%r11, %r13), %rax
    mov     %r15, %r9
.Lsk:
    vmovsd  (%r9), %xmm2           # a_k = A[k*m+i]
    vmulsd  (%rax), %xmm2, %xmm1   # a_k * B[k][offs]
    vaddsd  (%r11), %xmm1, %xmm1   # accumulate into row i
    vmovsd  %xmm1, (%r11)
    add     %r12, %r9
    add     %r13, %rax
    dec     %r10
    jne     .Lsk
    inc     %r8
    jmp     .Ls

    # ---------- scale row i by alpha ----------
.Lscale:
    xor     %r8, %r8
.Lsc4:
    cmp     %rcx, %r8
    jg      .Lsc2
    vmulpd  (%rbx, %r8, 8), %xmm15, %xmm1      # offs+0..1
    vmovupd %xmm1, (%rbx, %r8, 8)
    vmulpd  16(%rbx, %r8, 8), %xmm15, %xmm1    # offs+2..3
    vmovupd %xmm1, 16(%rbx, %r8, 8)
    add     $4, %r8
    jmp     .Lsc4
.Lsc2:
    cmp     %rdi, %r8
    jg      .Lscs
    vmulpd  (%rbx, %r8, 8), %xmm15, %xmm1      # offs+0..1
    vmovupd %xmm1, (%rbx, %r8, 8)
    add     $2, %r8
    jmp     .Lsc2
.Lscs:
    cmp     %rsi, %r8
    jge     .Lnext
    vmulsd  (%rbx, %r8, 8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rbx, %r8, 8)
    inc     %r8
    jmp     .Lscs

    # ---------- advance to next row ----------
.Lnext:
    add     %r13, %rbx              # next B row
    add     %r12, %r15              # A column start advances by m+1 doubles
    add     $8, %r15
    inc     %r14
    cmp     %rdx, %r14              # i < m ?
    jb      .Li

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   trmm, .-trmm
