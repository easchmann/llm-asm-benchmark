/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * rdi = n, rsi = L, rdx = x, rcx = y
 *
 * For each row i:  y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * Register use:
 *   r8  = i (row index)
 *   r9  = pointer to start of row i (L + i*n)
 *   r10 = count = i + 1 (number of terms in row i)
 *   r11 = j (column index)
 *   rax = temporary for bound checks
 *   xmm0, xmm3 = partial sums
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    test    %rdi, %rdi
    jle     .Ldone

    xor     %r8, %r8                # i = 0
    mov     %rsi, %r9               # row pointer = L

.Louter:
    cmp     %rdi, %r8               # if i >= n, done
    jae     .Ldone

    lea     1(%r8), %r10            # count = i + 1
    xorpd   %xmm0, %xmm0            # acc0 = 0
    xorpd   %xmm3, %xmm3            # acc1 = 0
    xor     %r11, %r11              # j = 0

    # ---- main loop: 4 elements per iteration ----
.Linner4:
    lea     4(%r11), %rax
    cmp     %r10, %rax              # if j+4 > count, leave
    ja      .Linner2_check
    movupd  (%r9,%r11,8), %xmm1
    movupd  16(%r9,%r11,8), %xmm2
    movupd  (%rdx,%r11,8), %xmm4
    movupd  16(%rdx,%r11,8), %xmm5
    mulpd   %xmm4, %xmm1
    mulpd   %xmm5, %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm3
    mov     %rax, %r11              # j += 4
    jmp     .Linner4

    # ---- possible 2-element step ----
.Linner2_check:
    addpd   %xmm3, %xmm0            # merge accumulators
    lea     2(%r11), %rax
    cmp     %r10, %rax              # if j+2 > count, skip
    ja      .Ltail1
    movupd  (%r9,%r11,8), %xmm1
    movupd  (%rdx,%r11,8), %xmm4
    mulpd   %xmm4, %xmm1
    addpd   %xmm1, %xmm0
    add     $2, %r11

    # ---- possible final scalar element ----
.Ltail1:
    cmp     %r10, %r11
    jae     .Lhsum
    movsd   (%r9,%r11,8), %xmm1
    mulsd   (%rdx,%r11,8), %xmm1
    addsd   %xmm1, %xmm0

    # ---- horizontal sum of xmm0 -> low lane ----
.Lhsum:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # xmm1 = [hi, hi]
    addsd   %xmm1, %xmm0            # xmm0.lo = lo + hi

    movsd   %xmm0, (%rcx,%r8,8)     # y[i] = sum

    lea     (%r9,%rdi,8), %r9       # next row: rowptr += n*8
    inc     %r8
    jmp     .Louter

.Ldone:
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
