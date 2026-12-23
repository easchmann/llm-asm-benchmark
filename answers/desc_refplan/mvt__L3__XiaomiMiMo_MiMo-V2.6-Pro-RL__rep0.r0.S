        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 5
mvt:
        # System V arguments:
        #   rdi = n      rsi = x1      rdx = x2
        #   rcx = y_1    r8  = y_2     r9  = A   (row-major n x n)
        #
        # x1[i] += sum_j A[i][j] * y_1[j]
        # x2[j] += sum_i A[i][j] * y_2[i]
        #
        # r9  : pointer to the current row of A
        # r10 : row index i
        # r11 : column index j
        # rax : n & -4   (vectorized column bound)

        movq    %rdi, %rax
        andq    $-4, %rax               # rax = n & -4
        xorl    %r10d, %r10d            # i = 0

        .p2align 4
.Lrow:
        vbroadcastsd (%r8,%r10,8), %ymm3    # ymm3 = [y_2[i]] x 4
        vxorpd  %ymm2, %ymm2, %ymm2         # dot accumulator (4 lanes)
        xorl    %r11d, %r11d                # j = 0
        cmpq    %rax, %r11
        jae     .Lreduce                    # n < 4: skip the vector part

        .p2align 4
.Lvec:                                          # j = 0,4,8,... < n & -4
        vmovupd (%r9,%r11,8), %ymm0             # a   = A[i][j..j+3]
        vmovupd (%rcx,%r11,8), %ymm1            # y   = y_1[j..j+3]
        vmulpd  %ymm1, %ymm0, %ymm1             # a*y
        vaddpd  %ymm1, %ymm2, %ymm2             # dot += a*y
        vmulpd  %ymm3, %ymm0, %ymm5             # a*y_2[i]
        vaddpd  (%rdx,%r11,8), %ymm5, %ymm4     # x2[j..j+3] + a*y_2[i]
        vmovupd %ymm4, (%rdx,%r11,8)
        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lvec

.Lreduce:
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm5             # [a0+a2, a1+a3]
        vhaddpd %xmm5, %xmm5, %xmm2             # xmm2[0] = full sum

        cmpq    %rdi, %r11
        jae     .Ldone                          # nothing left in the row

.Ltail:                                         # scalar columns j = rax .. n-1
        vmovsd  (%r9,%r11,8), %xmm0             # a = A[i][j]
        vmovsd  (%rcx,%r11,8), %xmm1            # y_1[j]
        vmulsd  %xmm1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2             # dot += a*y_1[j]
        vmulsd  (%r8,%r10,8), %xmm0, %xmm1      # a*y_2[i]
        vaddsd  (%rdx,%r11,8), %xmm1, %xmm3     # x2[j] + a*y_2[i]
        vmovsd  %xmm3, (%rdx,%r11,8)
        addq    $1, %r11
        cmpq    %rdi, %r11
        jb      .Ltail

.Ldone:
        vaddsd  (%rsi,%r10,8), %xmm2, %xmm2     # x1[i] + dot
        vmovsd  %xmm2, (%rsi,%r10,8)

        leaq    (%r9,%rdi,8), %r9               # next row of A: + 8*n bytes
        addq    $1, %r10
        cmpq    %rdi, %r10
        jb      .Lrow

        vzeroupper
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
