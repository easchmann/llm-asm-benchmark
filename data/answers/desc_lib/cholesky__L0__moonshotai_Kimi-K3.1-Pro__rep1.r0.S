    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    # rdi = n, rsi = A
    movq    %rdi, %r11
    salq    $3, %r11              # row stride in bytes
    movq    %rsi, %r8             # r8 = &A[j*n]
    xorl    %ecx, %ecx            # j = 0

.Louter:
    cmpq    %rdi, %rcx
    jge     .Lsuccess

    # d = A[j*n + j]
    movsd   (%r8,%rcx,8), %xmm0
    xorl    %edx, %edx            # k = 0

.Ldiagonal_loop:
    cmpq    %rcx, %rdx
    jge     .Ldiagonal_done
    movsd   (%r8,%rdx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Ldiagonal_loop

.Ldiagonal_done:
    # Continue only when d > 0.0; this also rejects NaNs.
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfailure

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)

    leaq    1(%rcx), %r9          # i = j + 1
    leaq    (%r8,%r11), %r10      # r10 = &A[i*n]

.Lcolumn_loop:
    cmpq    %rdi, %r9
    jge     .Lcolumn_done

    # s = A[i*n + j]
    movsd   (%r10,%rcx,8), %xmm2
    xorl    %edx, %edx            # k = 0

.Linner_loop:
    cmpq    %rcx, %rdx
    jge     .Linner_done
    movsd   (%r10,%rdx,8), %xmm1  # A[i*n + k]
    mulsd   (%r8,%rdx,8), %xmm1   # * A[j*n + k]
    subsd   %xmm1, %xmm2
    incq    %rdx
    jmp     .Linner_loop

.Linner_done:
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%r10,%rcx,8)

    incq    %r9
    addq    %r11, %r10
    jmp     .Lcolumn_loop

.Lcolumn_done:
    incq    %rcx
    addq    %r11, %r8
    jmp     .Louter

.Lfailure:
    leaq    1(%rcx), %rax
    ret

.Lsuccess:
    xorl    %eax, %eax
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
