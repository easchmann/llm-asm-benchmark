# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Computes:
#   y[0..n-1] = 0
#   for i in 0..m-1:
#       tmp[i]   = sum_j A[i][j] * x[j]
#       y[j]    += A[i][j] * tmp[i]     for all j
#
# Uses only AVX (VEX, 128/256-bit) instructions; no AVX-512, no FMA needed.

    .text
    .globl atax
    .type atax, @function

# Register assignment (System V args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp)
#   rbp : rows remaining (outer loop counter)
#   r12 : n
#   r13 : A base pointer
#   r14 : x base pointer
#   r15 : y base pointer
#   r11 : current row base pointer (A + i*n)
#   r9  : &tmp[i] (advances every row)
#   rax/rdx/rsi/rcx : scratch pointers/counters

atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rdi, %rbp                 # m
    mov    %rsi, %r12                 # n
    mov    %rdx, %r13                 # A
    mov    %rcx, %r14                 # x
    mov    %r8,  %r15                 # y
    mov    %r13, %r11                 # r11 = A (current row base)

    # ------------------------------------------------------------
    # Zero y[0..n-1] (its initial contents are undefined)
    # ------------------------------------------------------------
    mov    %r15, %rax
    mov    %r12, %rcx
    vxorpd %ymm7, %ymm7, %ymm7        # ymm7 = 0 (also zeroes xmm7)
.Lzero_vec:
    cmp    $4, %rcx
    jb     .Lzero_scalar
    vmovupd %ymm7, (%rax)
    add    $32, %rax
    sub    $4, %rcx
    jmp    .Lzero_vec
.Lzero_scalar:
    test   %rcx, %rcx
    je     .Lzero_done
.Lzero_scalar_loop:
    vmovsd %xmm7, (%rax)
    add    $8, %rax
    dec    %rcx
    jnz    .Lzero_scalar_loop
.Lzero_done:

    # ------------------------------------------------------------
    # Main loop over rows:  rbp = rows remaining
    # ------------------------------------------------------------
.Lrow_loop:
    # ---- tmp[i] = dot(row, x) ---------------------------------
    mov    %r11, %rdx                 # rdx = row pointer
    mov    %r14, %rsi                 # rsi = x pointer
    mov    %r12, %rcx                 # rcx = j counter (n)
    vxorpd %ymm0, %ymm0, %ymm0        # ymm0 = vector accumulator
    vxorpd %xmm2, %xmm2, %xmm2        # xmm2 = scalar accumulator (tail)

.Ldot_vec:
    cmp    $4, %rcx
    jb     .Ldot_scalar
    vmovupd (%rdx), %ymm1             # row[j..j+3]
    vmovupd (%rsi), %ymm3             # x[j..j+3]
    vmulpd %ymm1, %ymm3, %ymm1        # products
    vaddpd %ymm1, %ymm0, %ymm0        # accumulate
    add    $32, %rdx
    add    $32, %rsi
    sub    $4, %rcx
    jmp    .Ldot_vec

.Ldot_scalar:
    test   %rcx, %rcx
    je     .Ldot_hsum
.Ldot_scalar_loop:
    vmovsd (%rdx), %xmm3              # row[j]
    vmulsd (%rsi), %xmm3, %xmm3       # * x[j]
    vaddsd %xmm3, %xmm2, %xmm2        # accumulate
    add    $8, %rdx
    add    $8, %rsi
    dec    %rcx
    jnz    .Ldot_scalar_loop

.Ldot_hsum:
    # Horizontal sum of ymm0 into xmm0, plus scalar tail
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # {a0+a2, a1+a3}
    vpermilpd $1, %xmm0, %xmm1        # xmm1[63:0] = a1+a3
    vaddsd  %xmm1, %xmm0, %xmm0       # partial sums combined
    vaddsd  %xmm2, %xmm0, %xmm0       # add scalar-tail accumulator
    vmovsd  %xmm0, (%r9)              # tmp[i] = result
    vbroadcastsd (%r9), %ymm6         # ymm6 = tmp[i] in all lanes

    # ---- y[j] += row[j] * tmp[i]  for all j --------------------
    mov    %r11, %rdx                 # restart row pointer
    mov    %r15, %rax                 # rax = y pointer
    mov    %r12, %rcx                 # rcx = j counter (n)

.Lay_vec:
    cmp    $4, %rcx
    jb     .Lay_scalar
    vmulpd  (%rdx), %ymm6, %ymm5      # row[j..j+3] * tmp[i]
    vmovupd (%rax), %ymm7             # y[j..j+3]
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%rax)
    add    $32, %rdx
    add    $32, %rax
    sub    $4, %rcx
    jmp    .Lay_vec

.Lay_scalar:
    test   %rcx, %rcx
    je     .Lrow_end
.Lay_scalar_loop:
    vmovsd  (%rdx), %xmm5             # row[j]
    vmulsd  %xmm6, %xmm5, %xmm5       # * tmp[i]
    vmovsd  (%rax), %xmm7             # y[j]
    vaddsd  %xmm5, %xmm7, %xmm7
    vmovsd  %xmm7, (%rax)
    add    $8, %rdx
    add    $8, %rax
    dec    %rcx
    jnz    .Lay_scalar_loop

.Lrow_end:
    lea    (%r11,%r12,8), %r11        # advance row base by n doubles
    add    $8, %r9                    # advance tmp pointer
    dec    %rbp
    jnz    .Lrow_loop

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size atax, . - atax
