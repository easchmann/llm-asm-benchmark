# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# x1[i] += sum_j A[i][j] * y_1[j]
# x2[i] += sum_j A[j][i] * y_2[j]
# A is n x n, row-major; no arrays overlap; n >= 1.
# Uses AVX (256-bit), no AVX-512, no calls, System V AMD64 ABI.

        .text
        .globl  mvt
        .p2align 4
mvt:
        # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
        mov     %rdi, %rax              # rax = n & -4  (vector limit)
        and     $-4, %rax
        xor     %r10d, %r10d            # r10 = i (row index)

.Lrow_loop:
        cmp     %rdi, %r10
        jge     .Ldone

        vxorps  %ymm2, %ymm2, %ymm2     # ymm2 = row-dot-product accumulator
        vbroadcastsd (%r8,%r10,8), %ymm3 # ymm3 = y_2[i] broadcast

        xor     %r11d, %r11d            # r11 = j (column index)

.Lvec_loop:                             # j < n & -4: process 4 columns
        cmp     %rax, %r11
        jae     .Lreduce

        vmovupd (%r9,%r11,8), %ymm0     # A[i][j..j+3]
        vmulpd  (%rcx,%r11,8), %ymm0, %ymm4   # A * y_1[j..j+3]
        vaddpd  %ymm4, %ymm2, %ymm2     # accumulate row dot product

        vmulpd  %ymm3, %ymm0, %ymm5     # A * y_2[i]
        vaddpd  (%rdx,%r11,8), %ymm5, %ymm5   # + x2[j..j+3]
        vmovupd %ymm5, (%rdx,%r11,8)    # store back

        add     $4, %r11
        jmp     .Lvec_loop

.Lreduce:                               # reduce 4 lanes to scalar sum in xmm0
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm2, %xmm0, %xmm0     # lanes: (a0+a2), (a1+a3)
        vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = total sum

.Lscal_loop:                            # tail columns: j < n
        cmp     %rdi, %r11
        jae     .Lstore

        vmovsd  (%rcx,%r11,8), %xmm4    # y_1[j]
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4    # A[i][j] * y_1[j]
        vaddsd  %xmm4, %xmm0, %xmm0     # sum

        vmovsd  (%r9,%r11,8), %xmm5     # A[i][j]
        vmulsd  %xmm3, %xmm5, %xmm5     # * y_2[i]
        vaddsd  (%rdx,%r11,8), %xmm5, %xmm5   # + x2[j]
        vmovsd  %xmm5, (%rdx,%r11,8)

        inc     %r11
        jmp     .Lscal_loop

.Lstore:
        vaddsd  (%rsi,%r10,8), %xmm0, %xmm0   # x1[i] + sum
        vmovsd  %xmm0, (%rsi,%r10,8)

        lea     (%r9,%rdi,8), %r9       # advance to next row of A
        inc     %r10
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        ret
        .type   mvt, @function
        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
