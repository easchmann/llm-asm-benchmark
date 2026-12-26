/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]   for i = 0..n-1
 *
 * Register use (System V AMD64):
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *   r8  = i (row index)
 *   r9  = pointer to row i of L
 *   r10 = j (column index)
 *   r11 = i + 1 (number of terms in row i)
 *   xmm0 = packed accumulator, xmm1/xmm2 = temporaries
 *
 * Uses only SSE2. Upper-triangle entries of L are never read.
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    test    %rdi, %rdi
    jle     .Ldone

    xor     %r8, %r8                    # i = 0

.Lrow:
    cmp     %rdi, %r8                   # while i < n
    jge     .Ldone

    mov     %r8, %rax
    imul    %rdi, %rax                  # rax = i * n
    lea     (%rsi,%rax,8), %r9          # r9 = &L[i*n]

    xorpd   %xmm0, %xmm0                # acc = {0, 0}
    xor     %r10, %r10                  # j = 0
    lea     1(%r8), %r11                # count = i + 1

    # Vector loop: process two columns at a time while j+2 <= count
.Lvec:
    lea     2(%r10), %rax
    cmp     %r11, %rax
    jg      .Ltail
    movupd  (%r9,%r10,8), %xmm1         # L[i*n + j .. j+1]
    movupd  (%rdx,%r10,8), %xmm2        # x[j .. j+1]
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    add     $2, %r10
    jmp     .Lvec

    # Scalar tail: at most one remaining term
.Ltail:
    cmp     %r11, %r10
    jge     .Lreduce
    movsd   (%r9,%r10,8), %xmm1
    mulsd   (%rdx,%r10,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .Ltail

    # Horizontal sum of xmm0 into low lane
.Lreduce:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1               # xmm1 low = high lane of xmm0
    addsd   %xmm1, %xmm0                # xmm0 low = total

    movsd   %xmm0, (%rcx,%r8,8)         # y[i] = result
    inc     %r8
    jmp     .Lrow

.Ldone:
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
