# void atax(long m, long n, const double *A, const double *x,
#           const double *y_out /* unused name */, double *tmp)
#
# Actually: void atax(long m, long n, const double *A, const double *x,
#                     double *y, double *tmp)
#
# Computes tmp[i] = sum_j A[i][j] * x[j]        (i = 0..m-1)
# then         y[j]  = sum_i A[i][j] * tmp[i]   (j = 0..n-1)
#
# A is m x n row-major: A[i*n + j] = *(A + i*n + j).
# y is output only; tmp is scratch.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
# Uses ONLY SSE2 (guaranteed on every x86-64 CPU; no AVX/AVX2 needed,
# no function calls, no special OS support required beyond SSE2).

    .text
    .globl atax
    .p2align 4

# Register usage (System V args):
#   rdi = m  (row counter, saved on stack for pass 2)
#   rsi = n
#   rdx = A  (advanced to current row base)
#   rcx = x  (base pointer)
#   r8  = y  (base)
#   r9  = tmp (advancing pointer)
#   rax = byte offset of element j within current row  (j*8)
#   r11 = element countdown within current row
#   xmm0 = accumulator / broadcast of tmp[i]
#   xmm1, xmm2 = scratch

atax:
    push %rdi                           # save m for pass 2

    # ================= pass 1: tmp[i] = dot(A[i,:], x) =================
.Lp1row:
    pxor   %xmm0, %xmm0                 # zero 2-lane accumulator
    xor    %eax, %eax                   # byte offset = 0
    mov    %rsi, %r11                   # j = n
.Lp1v:
    cmp    $2, %r11
    jl     .Lp1tail
    movupd (%rdx,%rax), %xmm1           # A[i][j..j+1]
    mulpd  (%rcx,%rax), %xmm1           # * x[j..j+1]
    addpd  %xmm1, %xmm0                 # accumulate
    add    $16, %rax
    sub    $2, %r11
    jmp    .Lp1v
.Lp1tail:
    test   %r11, %r11
    jz     .Lp1sum
    movsd  (%rdx,%rax), %xmm1           # A[i][j]
    mulsd  (%rcx,%rax), %xmm1           # * x[j]
    addsd  %xmm1, %xmm0
    add    $8, %rax
    dec    %r11
    jnz    .Lp1tail
.Lp1sum:
    # horizontal add of the two lanes of xmm0
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1               # xmm1 low lane = original high lane
    addsd  %xmm1, %xmm0                 # xmm0 low = full dot product
    movsd  %xmm0, (%r9)                 # tmp[i] = dot
    add    $8, %r9                      # advance tmp
    mov    %rsi, %rax
    shl    $3, %rax
    add    %rax, %rdx                   # A -> next row base
    dec    %rdi
    jnz    .Lp1row

    # ==================== zero y ====================
    mov    %rsi, %r11
    xor    %eax, %eax
    pxor   %xmm0, %xmm0
    movapd %xmm0, %xmm1                 # two zero doubles at once
.Lzv:
    cmp    $2, %r11
    jl     .Lztail
    movupd %xmm1, (%r8,%rax)
    add    $16, %rax
    sub    $2, %r11
    jmp    .Lzv
.Lztail:
    test   %r11, %r11
    jz     .Lzdone
    movsd  %xmm0, (%r8,%rax)
    add    $8, %rax
    dec    %r11
    jnz    .Lztail
.Lzdone:

    # ============ pass 2: y[j] += A[i][j] * tmp[i] (all i) ============
    pop    %rdi                         # restore m
    mov    %rdi, %rax
    shl    $3, %rax
    sub    %rax, %r9                    # r9 -> tmp base again
.Lp2row:
    movsd  (%r9), %xmm0                 # tmp[i]
    unpcklpd %xmm0, %xmm0               # broadcast tmp[i] into both lanes
    mov    %rsi, %r11                   # j = n
    xor    %eax, %eax                   # byte offset = 0
.Lp2v:
    cmp    $2, %r11
    jl     .Lp2tail
    movupd (%rdx,%rax), %xmm1           # A[i][j..j+1]
    mulpd  %xmm0, %xmm1                 # * tmp[i]
    addpd  (%r8,%rax), %xmm1            # += y[j..j+1]
    movupd %xmm1, (%r8,%rax)
    add    $16, %rax
    sub    $2, %r11
    jmp    .Lp2v
.Lp2tail:
    test   %r11, %r11
    jz     .Lp2next
    movsd  (%rdx,%rax), %xmm1           # A[i][j]
    mulsd  %xmm0, %xmm1                 # * tmp[i]
    addsd  (%r8,%rax), %xmm1            # += y[j]
    movsd  %xmm1, (%r8,%rax)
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

    ret
