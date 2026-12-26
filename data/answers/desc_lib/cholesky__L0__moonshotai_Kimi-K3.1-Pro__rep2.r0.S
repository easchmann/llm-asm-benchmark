    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    # rdi = n, rsi = A
    xorl    %r8d, %r8d              # j = 0

.Louter:
    cmpq    %rdi, %r8
    jge     .Lsuccess

    # r10 = &A[j*n], xmm0 = A[j*n+j]
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r10
    movsd   (%r10,%r8,8), %xmm0

    # d -= A[j*n+k] * A[j*n+k], k = 0 .. j-1
    xorl    %ecx, %ecx
.Ldiag_loop:
    cmpq    %r8, %rcx
    jge     .Ldiag_done
    movsd   (%r10,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ldiag_loop

.Ldiag_done:
    # Proceed only if d > 0.0; unordered (NaN) also fails.
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja      .Lpositive
    leaq    1(%r8), %rax
    ret

.Lpositive:
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r10,%r8,8)
    movapd  %xmm0, %xmm3            # xmm3 = sqrt(d), preserved across i loop

    leaq    1(%r8), %r9             # i = j + 1
.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Lnext_column

    # r11 = &A[i*n], xmm1 = A[i*n+j]
    movq    %r9, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r11
    movsd   (%r11,%r8,8), %xmm1

    # s -= A[i*n+k] * A[j*n+k], k = 0 .. j-1
    xorl    %ecx, %ecx
.Linner_loop:
    cmpq    %r8, %rcx
    jge     .Linner_done
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   (%r10,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Linner_loop

.Linner_done:
    divsd   %xmm3, %xmm1
    movsd   %xmm1, (%r11,%r8,8)
    incq    %r9
    jmp     .Lrow_loop

.Lnext_column:
    incq    %r8
    jmp     .Louter

.Lsuccess:
    xorl    %eax, %eax
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
