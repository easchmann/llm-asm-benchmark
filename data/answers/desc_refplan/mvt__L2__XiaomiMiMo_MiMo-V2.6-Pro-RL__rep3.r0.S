        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        # Arguments (System V):
        #   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
        # A is row-major n x n; x1 = x1 + A*y_1 ; x2 = x2 + A^T*y_2

        movq    %rdi, %rax
        andq    $-4, %rax               # rax = n & -4  (columns handled in SIMD)

        xorl    %r10d, %r10d            # i = 0

.Lrow:
        cmpq    %rdi, %r10
        jge     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2             # dot accumulator for row i
        vbroadcastsd (%r8, %r10, 8), %ymm3      # ymm3 = y_2[i] broadcast, 4 lanes
        vmovsd  (%r8, %r10, 8), %xmm6           # xmm6 = y_2[i] (scalar tail)

        xorl    %r11d, %r11d            # j = 0
        testq   %rax, %rax
        jz      .Lreduce

        .p2align 4
.Lvec:
        vmovupd (%r9, %r11, 8), %ymm0           # A[i][j..j+3]
        vmovupd (%rcx, %r11, 8), %ymm1          # y_1[j..j+3]
        vmulpd  %ymm1, %ymm0, %ymm1             # A * y_1 chunk
        vaddpd  %ymm1, %ymm2, %ymm2             # accumulate row dot product

        vmovupd (%rdx, %r11, 8), %ymm4          # x2[j..j+3]
        vmulpd  %ymm3, %ymm0, %ymm5             # A * y_2[i]
        vaddpd  %ymm5, %ymm4, %ymm4             # x2 += A * y_2[i]
        vmovupd %ymm4, (%rdx, %r11, 8)

        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

.Lreduce:
        # horizontal sum of ymm2 into the scalar low lane of xmm1
        vextractf128 $1, %ymm2, %xmm4           # lanes 2,3
        vaddpd  %xmm4, %xmm2, %xmm4             # (s0+s2, s1+s3)
        vunpckhpd %xmm4, %xmm4, %xmm5           # (s1+s3, ...)
        vaddsd  %xmm5, %xmm4, %xmm1             # xmm1[0] = simd part of dot product

        # scalar tail: columns rax .. n-1
        .p2align 4
.Lscalar:
        cmpq    %rdi, %r11
        jge     .Lx1

        vmovsd  (%r9, %r11, 8), %xmm0           # A[i][j]
        vmulsd  (%rcx, %r11, 8), %xmm0, %xmm2   # A[i][j] * y_1[j]
        vaddsd  %xmm2, %xmm1, %xmm1             # accumulate
        vmulsd  %xmm6, %xmm0, %xmm2             # A[i][j] * y_2[i]
        vaddsd  (%rdx, %r11, 8), %xmm2, %xmm4   # x2[j] + ...
        vmovsd  %xmm4, (%rdx, %r11, 8)

        incq    %r11
        jmp     .Lscalar

.Lx1:
        vmovsd  (%rsi, %r10, 8), %xmm2          # x1[i]
        vaddsd  %xmm1, %xmm2, %xmm2             # x1[i] += row dot product
        vmovsd  %xmm2, (%rsi, %r10, 8)

        incq    %r10
        leaq    (%r9, %rdi, 8), %r9             # advance to next row of A (+ 8*n bytes)
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
