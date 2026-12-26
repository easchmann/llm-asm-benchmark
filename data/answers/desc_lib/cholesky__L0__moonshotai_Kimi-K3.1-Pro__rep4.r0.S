.text
.globl cholesky
.type cholesky, @function

cholesky:
    /* rdi = n, rsi = A, rcx = j */
    xorl    %ecx, %ecx

.Louter:
    cmpq    %rdi, %rcx
    jge     .Lsuccess

    /* r10 = &A[j*n], xmm0 = A[j*n+j] */
    movq    %rcx, %r8
    imulq   %rdi, %r8
    leaq    (%rsi,%r8,8), %r10
    movsd   (%r10,%rcx,8), %xmm0

    /* d -= A[j*n+k] * A[j*n+k], for k = 0 .. j-1 */
    xorl    %r9d, %r9d
    testq   %rcx, %rcx
    je      .Ld_ready

.Ld_loop:
    movsd   (%r10,%r9,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %rcx, %r9
    jb      .Ld_loop

.Ld_ready:
    /* Return j+1 unless d > 0.  This also rejects NaNs. */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfailure

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r10,%rcx,8)

    /* r11 = i = j+1 */
    leaq    1(%rcx), %r11

.Li_test:
    cmpq    %rdi, %r11
    jge     .Lnext_j

    /* r8 = &A[i*n], xmm2 = s = A[i*n+j] */
    movq    %r11, %r8
    imulq   %rdi, %r8
    leaq    (%rsi,%r8,8), %r8
    movsd   (%r8,%rcx,8), %xmm2

    /* s -= A[i*n+k] * A[j*n+k], for k = 0 .. j-1 */
    xorl    %r9d, %r9d
    testq   %rcx, %rcx
    je      .Ls_ready

.Ls_loop:
    movsd   (%r8,%r9,8), %xmm1
    mulsd   (%r10,%r9,8), %xmm1
    subsd   %xmm1, %xmm2
    incq    %r9
    cmpq    %rcx, %r9
    jb      .Ls_loop

.Ls_ready:
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%r8,%rcx,8)

    incq    %r11
    jmp     .Li_test

.Lnext_j:
    incq    %rcx
    jmp     .Louter

.Lfailure:
    leaq    1(%rcx), %rax
    ret

.Lsuccess:
    xorl    %eax, %eax
    ret

.size cholesky, .-cholesky
.section .note.GNU-stack,"",@progbits
