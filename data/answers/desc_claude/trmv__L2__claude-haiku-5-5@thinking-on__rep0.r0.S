/* void trmv(long n, const double *L, const double *x, double *y)
 * y = L * x, with L n x n lower triangular, row-major.
 *
 * Row i uses only columns j <= i, so each output y[i] is a dot product
 * of the first i+1 entries of row i with x[0..i]. Entries above the
 * diagonal are never read.
 *
 * Registers:
 *   rdi = n, rdx = x, rcx = y
 *   r9  = pointer to start of current row of L
 *   r8  = i (current row)
 *   rsi = k = i+1 (number of terms in the current row)
 *   r10 = j (current column)
 *   r11 = row stride in bytes (n*8)
 *   rax = scratch
 *   ymm0, ymm1 = vector accumulators; xmm0 = final scalar sum
 *
 * Only caller-saved registers are used, so no callee-saved state is pushed.
 * No AVX-512 and no FMA are used.
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    (,%rdi,8), %r11         # r11 = row stride in bytes
    movq    %rsi, %r9               # r9  = current row pointer (row 0)
    xorl    %r8d, %r8d              # r8  = i = 0

.Lrow:
    leaq    1(%r8), %rsi            # rsi = k = i + 1
    xorl    %r10d, %r10d            # r10 = j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    # ---- main loop: 8 terms per iteration (two ymm accumulators) ----
.Lv8:
    leaq    8(%r10), %rax
    cmpq    %rsi, %rax
    ja      .Lv4                    # fewer than 8 terms left
    vmovupd     (%r9,%r10,8), %ymm2
    vmulpd      (%rdx,%r10,8), %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0
    vmovupd     32(%r9,%r10,8), %ymm3
    vmulpd      32(%rdx,%r10,8), %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1
    movq    %rax, %r10
    jmp     .Lv8

    # ---- optional 4-term step ----
.Lv4:
    leaq    4(%r10), %rax
    cmpq    %rsi, %rax
    ja      .Lred                   # fewer than 4 terms left
    vmovupd     (%r9,%r10,8), %ymm2
    vmulpd      (%rdx,%r10,8), %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0
    movq    %rax, %r10

    # ---- horizontal reduction of ymm0 + ymm1 into xmm0[0] ----
.Lred:
    vaddpd      %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vhaddpd     %xmm0, %xmm0, %xmm0

    # ---- scalar tail (0..3 remaining terms) ----
.Lsc:
    cmpq    %rsi, %r10
    jae     .Lst
    vmovsd      (%r9,%r10,8), %xmm2
    vmulsd      (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd      %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Lsc

    # ---- store y[i] and advance to next row ----
.Lst:
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    addq    %r11, %r9
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper

.Ldone:
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
