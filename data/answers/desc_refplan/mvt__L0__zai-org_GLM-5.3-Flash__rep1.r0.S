# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]
# x2[j] += sum_i A[i*n+j] * y_2[i]   (i.e. for each row i, x2[j] += A[i][j]*y_2[i])
#
# System V: n=rdi, x1=rsi, x2=rdx, y_1=rcx, y_2=r8, A=r9

        .text
        .globl  mvt
        .p2align 4
mvt:
        # r9 walks the rows of A; r10 = i; r11 = j; rdi = n
        # rax = n & -4 (vector-loop bound)
        xor     %r10d, %r10d                    # i = 0

.Lrow_loop:
        vxorps  %ymm2, %ymm2, %ymm2             # accumulator for x1[i]
        vbroadcastsd (%r8,%r10,8), %ymm3        # y_2[i] broadcast

        mov     %rdi, %rax
        and     $-4, %rax                       # n & ~3  (full 4-wide blocks)

        xor     %r11d, %r11d                    # j = 0
.Lvec_loop:
        cmp     %rax, %r11
        jae     .Lreduce
        vmovupd (%r9,%r11,8), %ymm0             # A[i][j .. j+3]
        vmovupd (%rcx,%r11,8), %ymm1            # y_1[j .. j+3]
        vmulpd  %ymm1, %ymm0, %ymm4             # A * y_1
        vaddpd  %ymm4, %ymm2, %ymm2             # acc += A * y_1

        vmovupd (%rdx,%r11,8), %ymm4            # x2[j .. j+3]
        vmulpd  %ymm3, %ymm0, %ymm5             # A * y_2[i]
        vaddpd  %ymm5, %ymm4, %ymm4             # x2 += A * y_2[i]
        vmovupd %ymm4, (%rdx,%r11,8)

        add     $4, %r11
        jmp     .Lvec_loop

.Lreduce:
        # horizontal reduction of ymm2 (4 partial sums, one per lane)
        vextractf128 $1, %ymm2, %xmm0           # lanes 2,3
        vaddpd  %xmm0, %xmm2, %xmm2             # (d0+d2, d1+d3)
        vpermilpd $1, %xmm2, %xmm1              # swap: (d1+d3, d0+d2)
        vaddsd  %xmm1, %xmm2, %xmm2             # total sum in xmm2

.Lsca_loop:
        cmp     %rdi, %r11
        jae     .Lrow_done
        vmovsd  (%r9,%r11,8), %xmm0             # A[i][j]
        vmovsd  (%rcx,%r11,8), %xmm1            # y_1[j]
        vmulsd  %xmm1, %xmm0, %xmm1             # A * y_1[j]
        vaddsd  %xmm1, %xmm2, %xmm2             # accumulate into x1[i] sum

        vmovsd  (%rdx,%r11,8), %xmm4            # x2[j]
        vmulsd  %xmm3, %xmm0, %xmm0             # A * y_2[i]
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%r11,8)            # x2[j] += A * y_2[i]

        inc     %r11
        jmp     .Lsca_loop

.Lrow_done:
        vmovsd  (%rsi,%r10,8), %xmm0            # x1[i]
        vaddsd  %xmm2, %xmm0, %xmm0             # += full row dot product
        vmovsd  %xmm0, (%rsi,%r10,8)

        inc     %r10
        cmp     %rdi, %r10
        jae     .Ldone

        mov     %rdi, %rax
        shl     $3, %rax                        # 8*n
        add     %rax, %r9                       # advance to next row of A
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        ret
