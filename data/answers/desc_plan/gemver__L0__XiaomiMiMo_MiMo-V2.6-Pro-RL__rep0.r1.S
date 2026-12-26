# ---------------------------------------------------------------------------
# gemver  --  x86-64 (System V AMD64 ABI), GNU assembler, AT&T syntax
#
#   A is n x n stored row-major: element (i,j) is A[i*n + j]
#
#   for i,j:  A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
#   for i,j:  x[i]   += beta * A[j,i] * y[j]
#   for i:    x[i]   += z[i]
#   for i,j:  w[i]   += alpha * A[i,j] * x[j]
#
# The implementation reproduces the evaluation order of the C source
# exactly (element by element, in increasing j), therefore no
# re-association error is introduced.  Every loop runs exactly n times
# and touches exactly n elements; no vector/scalar tail splitting is
# used, so there is no risk of mis-sized blocks.
#
# Entry state (System V AMD64):
#   %rdi = n, %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
#   %xmm0 = alpha, %xmm1 = beta
#   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z
#
# Only caller-saved registers are used (no calls are made), so nothing
# needs to be saved and the stack arguments remain at 8/16/24/32(%rsp)
# for the whole function.
#
#   %xmm14 = n, %xmm15 = A, %xmm13 = alpha, %xmm12 = beta (persistent)
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl  gemver
    .type   gemver, @function
gemver:
    vmovq   %rdi, %xmm14            # xmm14 = n        (kept for the whole run)
    vmovq   %rsi, %xmm15            # xmm15 = A          "
    vmovapd %xmm0, %xmm13           # xmm13 = alpha      "
    vmovapd %xmm1, %xmm12           # xmm12 = beta       "

# ===========================================================================
# Pass 1:  A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j]
#
#   %rsi          walks A row by row (n rows x n columns, 8 bytes each);
#                 after a row has been walked, %rsi already points at the
#                 next row (rows are contiguous), so no stride is needed.
#   %rdx, %r8     walk u1 / u2 (advanced by 8 once per row)
#   %rcx, %r9     walk v1 / v2 (reset to the base of each array per row)
#   %xmm3,%xmm4   u1[i], u2[i]   (hoisted once per row)
#   %rax          columns left, %rdi rows left
# ===========================================================================
    vmovq   %rcx, %xmm10            # xmm10 = v1 base (needed to reset the walk)
    vmovq   %r9,  %xmm11            # xmm11 = v2 base
    vmovq   %xmm15, %rsi            # rsi = A walk
    vmovq   %xmm14, %rdi            # rows left

.L1_rows:
    vmovsd  (%rdx), %xmm3           # xmm3 = u1[i]
    vmovsd  (%r8),  %xmm4           # xmm4 = u2[i]
    vmovq   %xmm10, %rcx            # reset v1 walk
    vmovq   %xmm11, %r9             # reset v2 walk
    vmovq   %xmm14, %rax            # columns left = n

.L1_cols:
    vmulsd  (%rcx), %xmm3, %xmm0    # u1[i]*v1[j]
    vmulsd  (%r9),  %xmm4, %xmm1    # u2[i]*v2[j]
    vmovsd  (%rsi), %xmm2           # A[i,j]
    vaddsd  %xmm0, %xmm2, %xmm2     # A + u1*v1
    vaddsd  %xmm1, %xmm2, %xmm2     # + u2*v2        (same order as the C code)
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    addq    $8, %rcx
    addq    $8, %r9
    decq    %rax
    jne     .L1_cols

    addq    $8, %rdx                # u1[i+1]
    addq    $8, %r8                 # u2[i+1]
    decq    %rdi
    jne     .L1_rows

# ===========================================================================
# Pass 2:  x[i] = x[i] + beta * A[j*n+i] * y[j]   (over j = 0 .. n-1)
#
#   %r10 = 8*n (byte stride of one row of A)
#   %r11 = A + 8*i      (fixed for the whole inner j loop, +8 per i)
#   %rsi = walking pointer into column j*n+i of A (+8*n per j)
#   %rdx = x[i] walk (+8 per i), %r9 = y walk (+8 per j)
#   %rax = j counter, %rdi = i counter
#   %xmm0 = running value of x[i]
# ===========================================================================
    vmovq   %xmm14, %r10
    salq    $3, %r10                # r10 = 8*n
    vmovq   %xmm15, %r11            # r11 = A + 8*i  (i = 0)
    movq    16(%rsp), %rdx          # rdx = x walk
    vmovq   %xmm14, %rdi            # i counter = n

.L2_i:
    movq    %r11, %rsi              # A walk for this column
    movq    24(%rsp), %r9           # y walk (re-loaded from the cheap stack slot)
    vmovq   %xmm14, %rax            # j counter = n
    vmovsd  (%rdx), %xmm0           # cur = x[i]

.L2_j:
    vmovsd  (%rsi), %xmm1           # A[j*n+i]
    vmulsd  %xmm12, %xmm1, %xmm1    # beta * A[j*n+i]
    vmulsd  (%r9),  %xmm1, %xmm1    # * y[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # cur += (beta * A[j*n+i]) * y[j]
    addq    %r10, %rsi              # next j  (next row of A)
    addq    $8, %r9                 # y[j+1]
    decq    %rax
    jne     .L2_j

    vmovsd  %xmm0, (%rdx)           # x[i] = cur
    addq    $8, %r11                # next column of A
    addq    $8, %rdx                # x[i+1]
    decq    %rdi
    jne     .L2_i

# ===========================================================================
# Pass 3:  x[i] = x[i] + z[i]
# ===========================================================================
    movq    16(%rsp), %rdx          # x walk
    movq    32(%rsp), %rsi          # z walk
    vmovq   %xmm14, %rax            # n

.L3:
    vmovsd  (%rdx), %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rax
    jne     .L3

# ===========================================================================
# Pass 4:  w[i] = w[i] + alpha * A[i*n+j] * x[j]   (over j = 0 .. n-1)
#
#   %r10 = 8*n (row stride of A)
#   %r11 = A + 8*n*i   (walking row base, +8*n per i)
#   %rsi = row walk of A (+8 per j), %r9 = x walk (+8 per j)
#   %rdx = w walk (+8 per i), %rax = j counter, %rdi = i counter
# ===========================================================================
    vmovq   %xmm14, %r10
    salq    $3, %r10
    vmovq   %xmm15, %r11            # r11 = A + 8*n*i  (i = 0)
    movq    8(%rsp), %rdx           # w walk
    vmovq   %xmm14, %rdi            # i counter = n

.L4_rows:
    movq    %r11, %r8               # A row walk
    movq    16(%rsp), %r9           # x walk (x is re-read from its base, cheap)
    vmovq   %xmm14, %rax            # j counter = n
    vmovsd  (%rdx), %xmm0           # cur = w[i]

.L4_cols:
    vmovsd  (%r8), %xmm1            # A[i,j]
    vmulsd  %xmm13, %xmm1, %xmm1    # alpha * A[i,j]
    vmulsd  (%r9),  %xmm1, %xmm1    # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # cur += (alpha * A[i,j]) * x[j]
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jne     .L4_cols

    vmovsd  %xmm0, (%rdx)           # w[i] = cur
    addq    %r10, %r11              # next row of A
    addq    $8, %rdx                # w[i+1]
    decq    %rdi
    jne     .L4_rows

    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
