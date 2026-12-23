/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * Uses AVX (4 doubles per step, no FMA) over the row prefix of length i+1,
 * then a scalar tail. Entries above the diagonal are never read.
 *
 * Arguments (System V):
 *   %rdi = n, %rsi = L, %rdx = x, %rcx = y
 */

    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %r9               # r9 = &L[i][0]

.Lrow:
    leaq    1(%r8), %r10            # r10 = i + 1 (number of terms in row i)
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    xorl    %r11d, %r11d            # j = 0

    # ---- vector loop: 4 terms per iteration ----
.Lvec:
    leaq    4(%r11), %rax
    cmpq    %r10, %rax
    jg      .Lvec_done
    vmovupd (%r9,%r11,8), %ymm1     # L[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Lvec

.Lvec_done:
    # horizontal reduction of ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # ---- scalar tail ----
.Ltail:
    cmpq    %r10, %r11
    jge     .Lstore
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum

    leaq    (%r9,%rdi,8), %r9       # next row: r9 += n*8
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow

    vzeroupper

.Ldone:
    ret

    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
