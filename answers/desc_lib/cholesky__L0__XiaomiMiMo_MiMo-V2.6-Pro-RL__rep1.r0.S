    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#
#   rdi = n, rsi = A   (System V AMD64)
#
# Register map
#   r8  = n
#   r9  = A (base)
#   r11 = 8*n          row stride in bytes
#   r13 = j            current column / row being eliminated
#   r14 = &A[j*n]      base pointer of row j
#   r12 = number of rows i > j left to process
#   rbx = base pointer of the current row i (block of 4: rbx, r10, rdx, rsi)
#   xmm14 = d = sqrt(d)   (divisor for the current column)
#   xmm15 = 0.0           (for the positivity test)

cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r8                   # r8 = n
    movq    %rsi, %r9                   # r9 = A
    leaq    0(,%rdi,8), %r11            # r11 = 8*n  (row stride)
    pxor    %xmm15, %xmm15              # xmm15 = 0.0

    xorl    %r13d, %r13d                # j = 0
    movq    %r9, %r14                   # r14 = &A[0*n] = A

    testq   %r8, %r8
    jle     .Lret0

    # ---------------- j loop ------------------------------------------
.Lj_loop:
    cmpq    %r8, %r13
    jge     .Lret0

    # d = A[j*n + j]
    movsd   (%r14,%r13,8), %xmm0

    # for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k];
    xorl    %ecx, %ecx
    testq   %r13, %r13
    jz      .Ldiag_done
.Ldiag_k:
    movsd   (%r14,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ldiag_k

.Ldiag_done:
    # if (!(d > 0.0)) return j + 1;      (also catches NaN and -0.0)
    ucomisd %xmm15, %xmm0
    jbe     .Lbad

    sqrtsd  %xmm0, %xmm14               # d = sqrt(d)
    movsd   %xmm14, (%r14,%r13,8)       # A[j*n+j] = d

    # rows i = j+1 .. n-1 remaining
    movq    %r8, %r12
    subq    %r13, %r12
    decq    %r12
    jz      .Lnext_j

    leaq    (%r14,%r11), %rbx           # rbx = &A[(j+1)*n]

    # ---------------- i loop: 4 rows at a time -----------------------
.Li_block:
    cmpq    $4, %r12
    jl      .Li_tail

    leaq    (%rbx,%r11),   %r10         # row i+1
    leaq    (%rbx,%r11,2), %rdx         # row i+2
    leaq    (%r10,%r11,2), %rsi         # row i+3

    # s_q = A[(i+q)*n + j]
    movsd   (%rbx,%r13,8), %xmm0
    movsd   (%r10,%r13,8), %xmm1
    movsd   (%rdx,%r13,8), %xmm2
    movsd   (%rsi,%r13,8), %xmm3

    xorl    %ecx, %ecx
    testq   %r13, %r13
    jz      .Lblock_kdone

    # for (k = 0; k < j; k++) s_q -= A[(i+q)*n+k] * A[j*n+k];
.Lblock_k:
    movsd   (%r14,%rcx,8), %xmm4        # t = A[j*n+k]
    movsd   (%rbx,%rcx,8), %xmm5
    movsd   (%r10,%rcx,8), %xmm6
    movsd   (%rdx,%rcx,8), %xmm7
    movsd   (%rsi,%rcx,8), %xmm8
    mulsd   %xmm4, %xmm5
    mulsd   %xmm4, %xmm6
    mulsd   %xmm4, %xmm7
    mulsd   %xmm4, %xmm8
    subsd   %xmm5, %xmm0
    subsd   %xmm6, %xmm1
    subsd   %xmm7, %xmm2
    subsd   %xmm8, %xmm3
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lblock_k

.Lblock_kdone:
    # A[(i+q)*n+j] = s_q / d
    divsd   %xmm14, %xmm0
    divsd   %xmm14, %xmm1
    divsd   %xmm14, %xmm2
    divsd   %xmm14, %xmm3
    movsd   %xmm0, (%rbx,%r13,8)
    movsd   %xmm1, (%r10,%r13,8)
    movsd   %xmm2, (%rdx,%r13,8)
    movsd   %xmm3, (%rsi,%r13,8)

    leaq    (%rbx,%r11,4), %rbx
    subq    $4, %r12
    jmp     .Li_block

    # ---------------- i loop: remaining 1..3 rows --------------------
.Li_tail:
    testq   %r12, %r12
    jz      .Lnext_j

.Li_tail_row:
    movsd   (%rbx,%r13,8), %xmm0        # s = A[i*n+j]
    xorl    %ecx, %ecx
    testq   %r13, %r13
    jz      .Ltail_kdone
.Ltail_k:
    movsd   (%r14,%rcx,8), %xmm4        # t = A[j*n+k]
    movsd   (%rbx,%rcx,8), %xmm5        # u = A[i*n+k]
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm0
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ltail_k
.Ltail_kdone:
    divsd   %xmm14, %xmm0
    movsd   %xmm0, (%rbx,%r13,8)        # A[i*n+j] = s / d
    addq    %r11, %rbx
    decq    %r12
    jnz     .Li_tail_row

.Lnext_j:
    addq    %r11, %r14                  # advance to row j+1
    incq    %r13
    jmp     .Lj_loop

    # ---------------- exits ------------------------------------------
.Lbad:
    leaq    1(%r13), %rax               # return j+1
    jmp     .Lret

.Lret0:
    xorl    %eax, %eax                  # return 0
.Lret:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
