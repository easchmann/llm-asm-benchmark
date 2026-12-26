/* void mvt(long n, double *x1, double *x2, const double *y_1,
            const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * For each row j of A (row-major):
 *   x1[j] += sum_k A[j][k] * y_1[k]
 *   x2[k] += y_2[j] * A[j][k]   for all k
 * This yields x2[k] += sum_j A[j][k] * y_2[j] in a single pass over A.
 */

    .text
    .globl mvt
    .type  mvt, @function

mvt:
    push    %r12

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r12
    and     $-8, %r12              # r12 = n rounded down to a multiple of 8
    xor     %r10d, %r10d           # r10 = j (row index)

.Lrow:
    cmp     %rdi, %r10
    jge     .Ldone

    vbroadcastsd (%r8,%r10,8), %ymm8   # ymm8 = y_2[j] in all lanes
    vmovsd       (%r8,%r10,8), %xmm9   # xmm9 = y_2[j] (scalar, for tail)

    vxorpd  %ymm4, %ymm4, %ymm4        # dot accumulator 0
    vxorpd  %ymm6, %ymm6, %ymm6        # dot accumulator 1
    vxorpd  %xmm10, %xmm10, %xmm10     # scalar dot accumulator (tail)

    xor     %r11d, %r11d               # r11 = k (column index)

.Lvec:
    cmp     %r12, %r11
    jae     .Lvec_done

    vmovupd      (%r9,%r11,8), %ymm1   # A[j][k..k+3]
    vmovupd    32(%r9,%r11,8), %ymm2   # A[j][k+4..k+7]

    vmulpd       (%rcx,%r11,8), %ymm1, %ymm3
    vaddpd       %ymm3, %ymm4, %ymm4
    vmulpd     32(%rcx,%r11,8), %ymm2, %ymm5
    vaddpd       %ymm5, %ymm6, %ymm6

    vmulpd       %ymm8, %ymm1, %ymm1   # y_2[j] * A[j][k..k+3]
    vaddpd       (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd      %ymm1, (%rdx,%r11,8)

    vmulpd       %ymm8, %ymm2, %ymm2   # y_2[j] * A[j][k+4..k+7]
    vaddpd     32(%rdx,%r11,8), %ymm2, %ymm2
    vmovupd      %ymm2, 32(%rdx,%r11,8)

    add     $8, %r11
    jmp     .Lvec

.Lvec_done:
.Ltail:
    cmp     %rdi, %r11
    jae     .Ltail_done

    vmovsd       (%r9,%r11,8), %xmm1   # A[j][k]
    vmulsd       (%rcx,%r11,8), %xmm1, %xmm3
    vaddsd       %xmm3, %xmm10, %xmm10

    vmulsd       %xmm9, %xmm1, %xmm1   # y_2[j] * A[j][k]
    vaddsd       (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd       %xmm1, (%rdx,%r11,8)

    inc     %r11
    jmp     .Ltail

.Ltail_done:
    # Reduce the vector accumulators to a scalar.
    vaddpd       %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd       %xmm5, %xmm4, %xmm4
    vhaddpd      %xmm4, %xmm4, %xmm4
    vaddsd       %xmm10, %xmm4, %xmm4

    # x1[j] += dot
    vaddsd       (%rsi,%r10,8), %xmm4, %xmm4
    vmovsd       %xmm4, (%rsi,%r10,8)

    # Advance A to row j+1 (n*8 bytes per row).
    lea     (,%rdi,8), %rax
    add     %rax, %r9

    inc     %r10
    jmp     .Lrow

.Ldone:
    vzeroupper
    pop     %r12
    ret

    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
