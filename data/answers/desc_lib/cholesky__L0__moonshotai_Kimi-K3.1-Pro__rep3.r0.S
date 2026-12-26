    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    # rdi = n, rsi = A
    xorl    %r8d, %r8d              # j = 0

.Louter_loop:
    cmpq    %rdi, %r8
    jge     .Lsuccess

    # r9 = &A[j*n]
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r9

    # d = A[j*n+j]
    movsd   (%r9,%r8,8), %xmm0

    xorl    %r10d, %r10d            # k = 0
.Ldiag_sum_loop:
    cmpq    %r8, %r10
    jge     .Ldiag_sum_done

    movsd   (%r9,%r10,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0            # d -= A[j*n+k] * A[j*n+k]

    incq    %r10
    jmp     .Ldiag_sum_loop

.Ldiag_sum_done:
    # Reject d <= 0 and NaN: continue only when d > 0.
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfailure

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)      # A[j*n+j] = sqrt(d)

    leaq    1(%r8), %r11            # i = j + 1
.Lrow_loop:
    cmpq    %rdi, %r11
    jge     .Lnext_column

    # rdx = &A[i*n]
    movq    %r11, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %rdx

    # s = A[i*n+j]
    movsd   (%rdx,%r8,8), %xmm2

    xorl    %r10d, %r10d            # k = 0
.Lrow_sum_loop:
    cmpq    %r8, %r10
    jge     .Lrow_sum_done

    movsd   (%rdx,%r10,8), %xmm3
    mulsd   (%r9,%r10,8), %xmm3
    subsd   %xmm3, %xmm2            # s -= A[i*n+k] * A[j*n+k]

    incq    %r10
    jmp     .Lrow_sum_loop

.Lrow_sum_done:
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx,%r8,8)     # A[i*n+j] = s / d

    incq    %r11
    jmp     .Lrow_loop

.Lnext_column:
    incq    %r8
    jmp     .Louter_loop

.Lfailure:
    leaq    1(%r8), %rax            # return j + 1
    ret

.Lsuccess:
    xorl    %eax, %eax              # return 0
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
