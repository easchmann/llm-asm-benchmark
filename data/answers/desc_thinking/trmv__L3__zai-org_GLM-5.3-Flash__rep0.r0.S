# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j<=i} L[i*n + j] * x[j]  (lower triangular mat-vec,
# row-major L, upper triangle ignored).
#
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx             # rbx = n
    mov  %rdx, %r12             # r12 = x (base)
    mov  %rcx, %r13             # r13 = y (output cursor)
    xor  %ebp, %ebp             # rbp = i (row index)

.Lrow_loop:
    mov  %rsi, %r14             # r14 = current row of L
    lea  1(%rbp), %r15          # r15 = elements to process in this row (i+1)
    mov  %r12, %rdx             # rdx = x cursor for this row
    vxorpd %xmm0, %xmm0, %xmm0  # xmm0 = scalar accumulator (tail sum)
    vxorpd %ymm1, %ymm1, %ymm1  # ymm1 = vector accumulator

.Lvec_loop:
    cmp  $4, %r15
    jl   .Ltail_loop
    vmovupd (%r14), %ymm2       # 4 doubles from row L
    vmovupd (%rdx), %ymm3       # 4 doubles from x
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add  $32, %r14
    add  $32, %rdx
    sub  $4, %r15
    jmp  .Lvec_loop

.Ltail_loop:
    test %r15, %r15
    jz   .Lhoriz
    vmovsd (%r14), %xmm2        # 1 double from row L
    vmovsd (%rdx), %xmm3        # 1 double from x
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add  $8, %r14
    add  $8, %rdx
    dec  %r15
    jmp  .Ltail_loop

.Lhoriz:
    # horizontal sum of ymm1 (4 lanes) into scalar xmm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1  # lanes: [a0+a2, a1+a3]
    vhaddpd %xmm1, %xmm1, %xmm1 # lane0: full sum
    vaddsd %xmm1, %xmm0, %xmm0  # add scalar tail contribution
    vmovsd %xmm0, (%r13)        # y[i] = result

    add  $8, %r13               # advance y
    lea  (%rsi,%rbx,8), %rsi    # L row pointer += n (next row)
    inc  %rbp
    cmp  %rbx, %rbp
    jl   .Lrow_loop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size trmv, .-trmv
