    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 7th arg (r) on stack
#
#   s[j] = sum_i r[i] * A[i*m + j]
#   q[i] = sum_j A[i*m + j] * p[j]

bicg:
    pushq   %r12
    pushq   %r13
    movq    24(%rsp), %r10          # r (7th argument; 8(%rsp) before 2 pushes)

    movq    %rdi, %r13
    shlq    $3, %r13                # r13 = m*8 (row stride in bytes)
    movq    %rdi, %r12
    andq    $-2, %r12               # r12 = m rounded down to even

    # ---- zero s[0..m-1] ----
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
zs_vec:
    cmpq    %r12, %rax
    jge     zs_tail
    movupd  %xmm0, (%rcx,%rax,8)
    addq    $2, %rax
    jmp     zs_vec
zs_tail:
    cmpq    %rdi, %rax
    jge     zs_done
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     zs_tail
zs_done:

    testq   %rsi, %rsi
    jle     finish

    # ---- main loop over rows i = 0..n-1 ----
    xorq    %r11, %r11              # i = 0
row_loop:
    movsd   (%r10,%r11,8), %xmm8    # ri = r[i]
    unpcklpd %xmm8, %xmm8           # broadcast ri to both lanes
    xorpd   %xmm9, %xmm9            # packed accumulator for q[i]
    xorq    %rax, %rax              # j = 0

col_vec:
    cmpq    %r12, %rax
    jge     col_hsum
    movupd  (%rdx,%rax,8), %xmm0    # A[i][j..j+1]
    movupd  (%r9,%rax,8), %xmm1     # p[j..j+1]
    movupd  (%rcx,%rax,8), %xmm2    # s[j..j+1]
    movapd  %xmm0, %xmm3
    mulpd   %xmm8, %xmm3            # ri * A
    addpd   %xmm3, %xmm2
    movupd  %xmm2, (%rcx,%rax,8)    # s[j..j+1] += ri * A
    mulpd   %xmm1, %xmm0            # A * p
    addpd   %xmm0, %xmm9
    addq    $2, %rax
    jmp     col_vec

col_hsum:                           # reduce the two lanes of xmm9 into low lane
    movapd  %xmm9, %xmm4
    unpckhpd %xmm4, %xmm4
    addsd   %xmm4, %xmm9

col_tail:
    cmpq    %rdi, %rax
    jge     col_done
    movsd   (%rdx,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    movsd   (%rcx,%rax,8), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm8, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm9
    incq    %rax
    jmp     col_tail

col_done:
    movsd   %xmm9, (%r8,%r11,8)     # q[i] = sum
    addq    %r13, %rdx              # advance A to next row
    incq    %r11
    cmpq    %rsi, %r11
    jl      row_loop

finish:
    popq    %r13
    popq    %r12
    ret

    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
