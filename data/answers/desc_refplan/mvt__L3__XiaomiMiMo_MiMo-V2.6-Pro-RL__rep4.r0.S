        .text
        .globl  mvt
        .type   mvt, @function

/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * System V:  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Registers used:
 *   rdi  = 8*n           : row stride in bytes / limit of the scalar loop
 *   rax  = 8*(n & -4)    : limit of the vector loop in bytes
 *   r9   = pointer to the current row of A (advanced by 8*n per row)
 *   r10  = byte offset of the current row index i (0 .. 8*n)
 *   r11  = byte offset of the current column j   (0 .. 8*n)
 *   ymm2 = lane-wise accumulator of A[i][*] * y_1[*]
 *   ymm3 = broadcast of y_2[i]
 *   ymm0/1/4/5, xmm0/1/2 = temporaries
 * Only caller-saved registers are used.
 */
mvt:
        movq    %rdi, %rax
        andq    $-4, %rax                   # rax = n & -4   (columns done vectorized)
        leaq    (,%rax,8), %rax             # rax = 8*(n & -4), byte limit of vector loop
        leaq    (,%rdi,8), %rdi             # rdi = 8*n, row stride == row byte length

        xorl    %r10d, %r10d                # i = 0 (byte offset)

        .p2align 4
.Lrow:
        cmpq    %rdi, %r10
        jae     .Ldone                      # i == n -> finished

        vbroadcastsd (%r8, %r10), %ymm3     # ymm3 = y_2[i] (all lanes)
        vxorpd  %ymm2, %ymm2, %ymm2         # accumulator = 0

        xorl    %r11d, %r11d                # j = 0 (byte offset)

        .p2align 4
.Lvec:
        cmpq    %rax, %r11
        jae     .Lreduce                    # vector columns exhausted

        vmovupd (%r9, %r11), %ymm0          # A[i][j..j+3]
        vmovupd (%rcx, %r11), %ymm1         # y_1[j..j+3]

        vmulpd  %ymm1, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2         # acc += A * y_1

        vmulpd  %ymm3, %ymm0, %ymm5         # A * y_2[i]
        vmovupd (%rdx, %r11), %ymm4
        vaddpd  %ymm4, %ymm5, %ymm4
        vmovupd %ymm4, (%rdx, %r11)         # x2[j..j+3] += A * y_2[i]

        addq    $32, %r11
        jmp     .Lvec

        .p2align 4
.Lreduce:
        # horizontal sum of the 4 lanes of ymm2 -> xmm0[0]
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm2, %xmm0, %xmm0         # [a0+a2, a1+a3]
        vpermilpd $1, %xmm0, %xmm1          # [a1+a3, a0+a2]
        vaddsd  %xmm1, %xmm0, %xmm0         # xmm0[0] = a0+a1+a2+a3

        .p2align 4
.Lscalar:
        cmpq    %rdi, %r11
        jae     .Lrowend                    # j == n -> row done

        vmovsd  (%r9, %r11), %xmm1          # A[i][j]
        vmulsd  (%rcx, %r11), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0         # sum += A[i][j] * y_1[j]

        vmulsd  %xmm3, %xmm1, %xmm1         # A[i][j] * y_2[i]  (xmm3[0] == y_2[i])
        vaddsd  (%rdx, %r11), %xmm1, %xmm2
        vmovsd  %xmm2, (%rdx, %r11)         # x2[j] += that

        addq    $8, %r11
        jmp     .Lscalar

        .p2align 4
.Lrowend:
        vaddsd  (%rsi, %r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi, %r10)         # x1[i] += row dot product

        addq    %rdi, %r9                   # next row of A
        addq    $8, %r10                    # i++
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
