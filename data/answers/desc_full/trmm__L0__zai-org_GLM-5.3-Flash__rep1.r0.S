# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each i in [0,m), j in [0,n):
#   B[i*n+j] = alpha * ( B[i*n+j] + sum_{k=i+1..m-1} A[k*m+i] * B[k*n+j] )
#
# Strategy: process rows i in ascending order (so source rows k>i are still
# untouched originals). For each row i, the destination row B[i*n .. i*n+n-1]
# serves directly as the accumulator (it is not needed as a source anymore).
# For every k > i we broadcast A[k*m+i] and do a vector axpy over columns j,
# dispatching on runtime n: 8-wide chunks, then one 4-wide chunk, then scalars.
# Finally the accumulator row is scaled by alpha and written back.

    .text
    .globl  trmm
    .p2align 4
    .type   trmm, @function
trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # System V args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    mov     %rcx, %rbp              # rbp = B base
    mov     %rdi, %r12
    shl     $3, %r12                # r12 = 8*m   (bytes per A row)
    mov     %rsi, %r13
    shl     $3, %r13                # r13 = 8*n   (bytes per B row)
    lea     (%rdx, %r12), %r15      # r15 = &A[(i+1)*m + i]; for i=0 that is A+m
    mov     %rdi, %rdx              # rdx = m
    lea     -8(%rsi), %rcx          # rcx = n - 8  (may be negative, signed cmp)
    lea     -4(%rsi), %rdi          # rdi = n - 4
    vbroadcastsd %xmm0, %ymm15     # ymm15 = alpha broadcast
    mov     %rbp, %rbx              # rbx = &B[i*n] (row i destination)
    xor     %r14, %r14              # r14 = i

.Li:
    # k iteration count = m - i - 1
    mov     %rdx, %r10
    sub     %r14, %r10
    dec     %r10
    jz      .Lscale                 # nothing to accumulate for the last row

    xor     %r8, %r8                # r8 = column offset (in doubles)

    # ---------- 8-wide (2 x ymm) chunks ----------
.L8:
    cmp     %rcx, %r8               # offs > n-8 ?
    jg      .L4
    mov     %rdx, %r10
    sub     %r14, %r10
    dec     %r10                    # restore k count
    lea     (%rbx, %r8, 8), %r11    # r11 = &B[i*n + offs]
    lea     (%r11, %r13), %rax      # rax = &B[k*n + offs], starting at row i+1
    mov     %r15, %r9               # r9 = &A[k*m + i], starting at k = i+1
.L8k:
    vbroadcastsd (%r9), %ymm4     # ymm4 = A[k*m+i]
    vmulpd  (%rax), %ymm4, %ymm1  # ymm1 = a_k * B[k][offs+0..3]
    vmulpd  32(%rax), %ymm4, %ymm2
    vaddpd  (%r11), %ymm1, %ymm1  # accumulate into row i
    vaddpd  32(%r11), %ymm2, %ymm2
    vmovupd %ymm1, (%r11)
    vmovupd %ymm2, 32(%r11)
    add     %r12, %r9
    add     %r13, %rax
    dec     %r10
    jne     .L8k
    add     $8, %r8
    jmp     .L8

    # ---------- 4-wide (xmm) chunk ----------
.L4:
    cmp     %rdi, %r8               # offs > n-4 ?
    jg      .Ls
    mov     %rdx, %r10
    sub     %r14, %r10
    dec     %r10
    lea     (%rbx, %r8, 8), %r11
    lea     (%r11, %r13), %rax
    mov     %r15, %r9
.L4k:
    vbroadcastsd (%r9), %ymm4
    vmulpd  (%rax), %ymm4, %ymm1
    vaddpd  (%r11), %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    add     %r12, %r9
    add     %r13, %rax
    dec     %r10
    jne     .L4k
    add     $4, %r8
    jmp     .L4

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
    vmovsd  (%r9), %xmm2           # xmm2 = A[k*m+i]
    vmulsd  (%rax), %xmm2, %xmm1   # xmm1 = a_k * B[k][offs]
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
.Ls8:
    cmp     %rcx, %r8
    jg      .Ls4
    vmulpd  (%rbx, %r8, 8), %ymm15, %ymm1
    vmovupd %ymm1, (%rbx, %r8, 8)
    add     $8, %r8
    jmp     .Ls8
.Ls4:
    cmp     %rdi, %r8
    jg      .Lss
    vmulpd  (%rbx, %r8, 8), %xmm0, %xmm1
    vmovupd %xmm1, (%rbx, %r8, 8)
    add     $4, %r8
    jmp     .Ls4
.Lss:
    cmp     %rsi, %r8
    jge     .Lnext
    vmulsd  (%rbx, %r8, 8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rbx, %r8, 8)
    inc     %r8
    jmp     .Lss

    # ---------- advance to next row ----------
.Lnext:
    add     %r13, %rbx              # rbx: next B row
    add     %r12, %r15              # A column start advances by (m+1) doubles
    add     $8, %r15
    inc     %r14
    cmp     %rdx, %r14              # i < m ?
    jb      .Li

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   trmm, .-trmm
