# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j<=i} L[i*n+j] * x[j]   (L lower triangular, row-major)
# GNU assembler, AT&T syntax, System V x86-64, AVX/FMA (AVX2) only.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    push   %r15
    push   %r13
    push   %r12

    mov    %rdi, %r12          # r12 = n
    mov    %rdx, %r13          # r13 = x (base)
    mov    %rsi, %r11          # r11 = current row pointer in L
    mov    %rcx, %rdx          # rdx = y walk pointer (one double per row)
    mov    %rdi, %r15
    shl    $3, %r15            # r15 = n * 8 : row stride in bytes
    xor    %r8, %r8            # r8 = i (row index)

.Lrow_loop:
    lea    1(%r8), %r9         # len = i + 1 (number of elements in this row)
    mov    %r9, %rcx
    shr    $2, %rcx            # rcx = number of full 4-double chunks
    and    $3, %r9             # r9 = tail count (0..3 scalar elements)

    mov    %r11, %rdi          # rdi = walk pointer into L row
    mov    %r13, %rsi          # rsi = walk pointer into x
    vxorpd %ymm0, %ymm0, %ymm0 # accumulator (zeros)

    test   %rcx, %rcx
    jz     .Lreduce

.Lvec_loop:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0   # acc += row * x
    add    $32, %rdi
    add    $32, %rsi
    dec    %rcx
    jnz    .Lvec_loop

.Lreduce:
    # horizontal sum of ymm0 into low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0        # [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0       # both sources equal -> total in both lanes

.Ltail:
    test   %r9, %r9
    jz     .Lstore
.Ltail_loop:
    movsd  (%rdi), %xmm1
    mulsd  (%rsi), %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rdi
    add    $8, %rsi
    dec    %r9
    jnz    .Ltail_loop

.Lstore:
    movsd  %xmm0, (%rdx)              # y[i] = result
    add    %r15, %r11                 # advance to next row of L
    add    $8, %rdx                   # advance y
    inc    %r8
    cmp    %r12, %r8
    jb     .Lrow_loop

    vzeroupper
    pop    %r12
    pop    %r13
    pop    %r15
    ret
    .size trmv, .-trmv
