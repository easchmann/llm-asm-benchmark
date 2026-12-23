    .text
    .globl spmv
    .type spmv, @function

# System V calling convention:
#   rdi = nrows
#   rsi = ncols           (unused)
#   rdx = rowptr (iterator, advanced)
#   rcx = col   (base)
#   r8  = val   (base)
#   r9  = x     (base)
#   y is passed on the stack; after push %r12 it lives at 16(%rsp).
#
# Register plan:
#   rdx   = rowptr iterator                (persistent across rows)
#   r11   = y iterator                     (persistent across rows)
#   rdi   = rows remaining
#   rsi   = val pointer (per row)
#   r10   = col pointer (per row)
#   rax   = remaining nnz / val end pointer
#   r12   = scratch (callee-saved -> saved/restored around call)

spmv:
    pushq   %r12
    movq    16(%rsp), %r11          # r11 = y

    testq   %rdi, %rdi
    jz      .L_done

.L_row:
    movq    (%rdx), %r10            # r10 = rowptr[i]      (start)
    movq    8(%rdx), %rax           # rax = rowptr[i+1]    (end)
    addq    $8, %rdx                # advance rowptr ptr
    subq    %r10, %rax              # rax = nnz count

    vpxorpd %ymm0, %ymm0, %ymm0     # ymm0 = 0 (accumulator)

    testq   %rax, %rax
    jz      .L_store                # empty row -> y[i] = 0

    leaq    (%r8, %r10, 8), %rsi    # rsi = &val[start]
    leaq    (%rcx, %r10, 8), %r10   # r10 = &col[start]

    cmpq    $4, %rax
    jb      .L_tail                 # fewer than 4 nonzeros -> scalar only

# ---- vector loop: accumulate 4 doubles at a time using gather ----
.L_vec:
    vpcmpeqd %ymm5, %ymm5, %ymm5    # gather mask: all lanes active
    vmovupd (%rsi), %ymm1           # ymm1 = 4 values
    vmovupd (%r10), %ymm2           # ymm2 = 4 column indices (int64)
    vpgatherqq %ymm3, (%r9, %ymm2), %ymm5   # ymm3 = x[col[0..3]]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %r10
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .L_vec

    # Horizontal reduction of ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm6   # xmm6 = high 128 bits
    vaddpd  %xmm6, %xmm0, %xmm0     # xmm0 = 2 sums
    vunpckhpd %xmm0, %xmm0, %xmm6   # xmm6[0] = xmm0[1]
    vaddsd  %xmm6, %xmm0, %xmm0     # xmm0[0] = full row sum so far

    testq   %rax, %rax
    jz      .L_store                # no remainder

# ---- scalar tail: handle remaining 1..3 (or all, if row < 4) ----
.L_tail:
    leaq    (%rsi, %rax, 8), %rax   # rax = end pointer of val slice

.L_tail_loop:
    movq    (%r10), %r12            # col index
    vmovsd  (%rsi), %xmm1           # value
    vmovsd  (%r9, %r12, 8), %xmm2   # x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # s += ...
    addq    $8, %rsi
    addq    $8, %r10
    cmpq    %rax, %rsi
    jb      .L_tail_loop

.L_store:
    vmovsd  %xmm0, (%r11)           # y[i] = s
    addq    $8, %r11

    decq    %rdi
    jnz     .L_row

.L_done:
    vzeroupper
    popq    %r12
    ret

    .size spmv, .-spmv
