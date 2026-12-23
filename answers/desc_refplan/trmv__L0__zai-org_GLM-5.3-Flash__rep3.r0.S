    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# System V: n = rdi, L = rsi, x = rdx, y = rcx
#
# Register usage:
#   rax     = 8*n (row stride of L in bytes)
#   r8      = row index i
#   r9      = column index j
#   r10     = i + 1 (exclusive bound for j)
#   r11     = (i+1) & -4 (4-element vector bound)
#   rsi     = pointer to start of current row of L
#   ymm0    = 4-lane accumulator, ymm1/xmm1 = temporaries
trmv:
    mov     %rdi, %rax
    shl     $3, %rax                # rax = 8*n
    xor     %r8d, %r8d              # i = 0

.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Ldone
    vpxor   %xmm0, %xmm0, %xmm0     # accumulator = 0
    lea     1(%r8), %r10            # r10 = i + 1
    mov     %r10, %r11
    and     $-4, %r11               # r11 = (i+1) & -4
    xor     %r9d, %r9d              # j = 0

.Lvec_loop:
    cmp     %r11, %r9               # j < (i+1) & -4 ?
    jge     .Lreduce
    vmovupd (%rdx,%r9,8), %ymm1     # x[j..j+3]
    vmulpd  (%rsi,%r9,8), %ymm1, %ymm1  # L[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    jmp     .Lvec_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # high two partial lanes
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a+b, c+d]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 lane0 = full sum

    mov     %r11, %r9               # scalar tail: j = r11 .. i
.Lscalar_loop:
    cmp     %r10, %r9               # j <= i ?  (j < i+1)
    jge     .Lstore
    vmovsd  (%rdx,%r9,8), %xmm1     # x[j]
    vmulsd  (%rsi,%r9,8), %xmm1, %xmm1  # L[i][j] * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    add     %rax, %rsi              # advance to next row of L
    inc     %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
