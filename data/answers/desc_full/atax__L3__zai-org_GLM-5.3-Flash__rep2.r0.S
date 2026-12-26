# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes tmp = A * x (m elements), then y = A^T * tmp (n elements).
# A is m x n row-major: A[i*n + j].
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (no AVX-512, no function calls).

    .text
    .globl atax
    .p2align 4

# Register usage:
#   rdi = m (row countdown, saved on stack for pass 2)
#   rsi = n
#   rdx = A (advanced to current row base)
#   rcx = x (base, re-indexed by byte offset rax each row)
#   r8  = y (base, re-indexed by byte offset rax)
#   r9  = tmp (advancing pointer)
#   rax = byte offset within current row (vector loop)
#   r11 = element countdown within current row
#   ymm0/xmm0 = accumulator / broadcast value
#   ymm1, ymm2 / xmm1, xmm2 = scratch

atax:
    push %rdi                           # save m (needed again in pass 2)

    # ---------------- pass 1: tmp[i] = dot(A[i,:], x) ----------------
.Lp1row:
    vxorpd %ymm0, %ymm0, %ymm0          # zero 4-lane accumulator
    xor    %eax, %eax                   # byte offset = 0
    mov    %rsi, %r11                   # j = n
.Lp1v:
    cmp    $4, %r11
    jl     .Lp1tail
    vmovupd (%rdx,%rax), %ymm1          # A[i][j..j+3]
    vmulpd (%rcx,%rax), %ymm1, %ymm1    # * x[j..j+3]
    vaddpd %ymm1, %ymm0, %ymm0          # accumulate
    add    $32, %rax
    sub    $4, %r11
    jmp    .Lp1v
.Lp1tail:
    test   %r11, %r11
    jz     .Lp1horiz
    vmovsd (%rdx,%rax), %xmm1           # A[i][j]
    vmulsd (%rcx,%rax), %xmm1, %xmm1    # * x[j]
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rax
    dec    %r11
    jnz    .Lp1tail
.Lp1horiz:
    vextractf128 $1, %ymm0, %xmm1       # high 2 lanes
    vaddpd  %xmm1, %xmm0, %xmm0         # lanes: a0+a2 | a1+a3
    vpermilpd $1, %xmm0, %xmm1          # replicate high lane
    vaddsd  %xmm1, %xmm0, %xmm0         # full horizontal sum
    vmovsd  %xmm0, (%r9)                # tmp[i] = dot
    add    $8, %r9                      # advance tmp
    mov    %rsi, %rax
    shl    $3, %rax
    add    %rax, %rdx                   # A -> next row base
    dec    %rdi
    jnz    .Lp1row

    # ---------------- zero y ----------------
    mov    %rsi, %r11
    xor    %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
.Lzv:
    cmp    $4, %r11
    jl     .Lztail
    vmovupd %ymm0, (%r8,%rax)
    add    $32, %rax
    sub    $4, %r11
    jmp    .Lzv
.Lztail:
    test   %r11, %r11
    jz     .Lzdone
    vmovsd %xmm0, (%r8,%rax)
    add    $8, %rax
    dec    %r11
    jnz    .Lztail
.Lzdone:

    # ---------------- pass 2: y[j] += A[i][j] * tmp[i] ----------------
    pop    %rdi                         # restore m
    mov    %rdi, %rax
    shl    $3, %rax
    sub    %rax, %r9                    # r9 -> tmp base again
.Lp2row:
    vmovsd (%r9), %xmm0                 # tmp[i]
    vbroadcastsd %xmm0, %ymm0           # broadcast (AVX2 reg form)
    mov    %rsi, %r11                   # j = n
    xor    %eax, %eax                   # byte offset = 0
.Lp2v:
    cmp    $4, %r11
    jl     .Lp2tail
    vmovupd (%r8,%rax), %ymm1           # y[j..j+3]
    vmulpd (%rdx,%rax), %ymm0, %ymm2    # tmp[i] * A[i][j..j+3]
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax)
    add    $32, %rax
    sub    $4, %r11
    jmp    .Lp2v
.Lp2tail:
    test   %r11, %r11
    jz     .Lp2next
    vmovsd (%r8,%rax), %xmm1            # y[j]
    vmulsd (%rdx,%rax), %xmm0, %xmm2    # tmp[i] * A[i][j]
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%rax)
    add    $8, %rax
    dec    %r11
    jnz    .Lp2tail
.Lp2next:
    mov    %rsi, %rax
    shl    $3, %rax
    add    %rax, %rdx                   # A -> next row base
    add    $8, %r9                      # advance tmp
    dec    %rdi
    jnz    .Lp2row

    vzeroupper
    ret
