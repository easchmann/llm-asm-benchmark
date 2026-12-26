    .text
    .globl  mvt
    .type   mvt, @function

/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Computes: x1 += A * y_1   and   x2 += A^T * y_2
 *
 * SysV args: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Register use inside:
 *   rax       = n & -4          (number of columns handled by the vector loop)
 *   r9        = pointer to current row of A, advanced by 8*n per row
 *   r10       = row index i
 *   r11       = column index j
 *   ymm2      = accumulator for row i . y_1 (4 lanes)
 *   ymm3      = y_2[i] broadcast to all 4 lanes
 *   ymm4,ymm5 = temporaries
 * Only caller-saved registers are used; the stack is untouched.
 */

mvt:
    movq    %rdi, %rax
    andq    $-4, %rax                   # rax = n & -4
    xorl    %r10d, %r10d                # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2         # clear row dot-product accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3    # ymm3 = y_2[i] in all lanes

    xorl    %r11d, %r11d                # j = 0

    /* ---- vector part: 4 columns per iteration ---- */
.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done

    vmovupd (%r9,%r11,8), %ymm4         # ymm4 = A[i][j..j+3]

    /* accumulate A[i][j..j+3] * y_1[j..j+3] */
    vmovupd (%rcx,%r11,8), %ymm5        # y_1[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2         # acc += A * y_1

    /* x2[j..j+3] += A[i][j..j+3] * y_2[i] */
    vmovupd (%rdx,%r11,8), %ymm5        # x2[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4         # A * y_2[i]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:

    /* ---- horizontal reduction of ymm2 -> scalar in xmm2 ---- */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2         # fold high half into low half
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2         # xmm2[0] = sum of the 4 lanes

    /* ---- scalar tail: remaining columns j < n ---- */
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done

    vmovsd  (%r9,%r11,8), %xmm4         # xmm4 = A[i][j]

    vmovsd  (%rcx,%r11,8), %xmm5        # y_1[j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2         # sum += A[i][j] * y_1[j]

    vmovsd  (%rdx,%r11,8), %xmm5        # x2[j]
    vmulsd  %xmm3, %xmm4, %xmm4         # A[i][j] * y_2[i] (low lane of ymm3)
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r11,8)        # x2[j] += ...

    addq    $1, %r11
    jmp     .Lscalar_loop
.Lscalar_done:

    /* x1[i] += sum */
    vmovsd  (%rsi,%r10,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r10,8)

    leaq    (%r9,%rdi,8), %r9           # advance to next row of A
    addq    $1, %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
