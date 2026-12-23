/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * SysV AMD64 args: rdi = n, rsi = L, rdx = x, rcx = y
 * Uses only caller-saved registers; calls nothing.
 */

        .text
        .globl  trmv
        .type   trmv, @function

trmv:
        test    %rdi, %rdi
        jle     .Ldone

        xor     %r8, %r8                # r8  = i (row index)
        mov     %rsi, %r9               # r9  = pointer to start of row i

.Lrow:
        lea     1(%r8), %r11            # r11 = count = i + 1
        xorpd   %xmm0, %xmm0            # accumulator A (2 lanes)
        xorpd   %xmm1, %xmm1            # accumulator B (2 lanes)
        xor     %r10, %r10              # r10 = j

        /* ---- vector loop: 4 products per iteration ---- */
.Lvec:
        lea     4(%r10), %rax
        cmp     %r11, %rax              # if j + 4 > count, stop
        ja      .Lvec_done
        movupd  (%r9,%r10,8), %xmm2     # L[i][j..j+1]
        movupd  16(%r9,%r10,8), %xmm3   # L[i][j+2..j+3]
        movupd  (%rdx,%r10,8), %xmm4    # x[j..j+1]
        movupd  16(%rdx,%r10,8), %xmm5  # x[j+2..j+3]
        mulpd   %xmm4, %xmm2
        mulpd   %xmm5, %xmm3
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm1
        add     $4, %r10
        jmp     .Lvec

.Lvec_done:
        /* reduce: xmm0 = (a0+a2, a1+a3), then low = sum of both lanes */
        addpd   %xmm1, %xmm0
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1
        addsd   %xmm1, %xmm0            # xmm0 low = partial sum

        /* ---- scalar tail: remaining (count - j) products ---- */
.Ltail:
        cmp     %r11, %r10
        jae     .Lstore
        movsd   (%r9,%r10,8), %xmm2
        mulsd   (%rdx,%r10,8), %xmm2
        addsd   %xmm2, %xmm0
        inc     %r10
        jmp     .Ltail

.Lstore:
        movsd   %xmm0, (%rcx,%r8,8)     # y[i] = sum

        /* advance row pointer by n * 8 bytes */
        mov     %rdi, %rax
        shl     $3, %rax
        add     %rax, %r9

        inc     %r8
        cmp     %rdi, %r8
        jb      .Lrow

.Ldone:
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
