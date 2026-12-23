# trmv: y = L * x  for a lower-triangular n x n matrix L (row-major).
#
# System V AMD64:   rdi = n, rsi = L, rdx = x, rcx = y
#
        .text
        .globl  trmv
        .type   trmv, @function
        .align  16
trmv:
        .cfi_startproc

        # rax = 8 * n = stride between consecutive rows of L (in bytes)
        leaq    (,%rdi,8), %rax
        xorl    %r8d, %r8d                  # i = 0

        .align  16
.Lrow:
        cmpq    %rdi, %r8
        jge     .Ldone

        leaq    1(%r8), %r10                # r10 = i + 1  (# of used entries)
        movq    %r10, %r11
        andq    $-8, %r11                   # length of the 8-wide vector part

        vxorpd  %ymm0, %ymm0, %ymm0         # accumulators
        vxorpd  %ymm3, %ymm3, %ymm3
        xorl    %r9d, %r9d                  # j = 0

        cmpq    %r11, %r9
        jae     .Lvec4

        .align  16
.Lvec8:
        vmovupd (%rsi,%r9,8), %ymm1         # L[i][j .. j+3]
        vmovupd (%rdx,%r9,8), %ymm2         # x[j .. j+3]
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        vmovupd 32(%rsi,%r9,8), %ymm4       # L[i][j+4 .. j+7]
        vmovupd 32(%rdx,%r9,8), %ymm5       # x[j+4 .. j+7]
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $8, %r9
        cmpq    %r11, %r9
        jb      .Lvec8

        vaddpd  %ymm3, %ymm0, %ymm0         # merge the two accumulators

.Lvec4:
        movq    %r10, %r11
        andq    $-4, %r11                   # length of the 4-wide vector part
        cmpq    %r11, %r9
        jae     .Lreduce

        .align  16
.Lvec4loop:
        vmovupd (%rsi,%r9,8), %ymm1
        vmovupd (%rdx,%r9,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        addq    $4, %r9
        cmpq    %r11, %r9
        jb      .Lvec4loop

.Lreduce:
        # horizontal sum of ymm0 into xmm0[0]
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0         # [p0+p2, p1+p3]
        vhaddpd %xmm0, %xmm0, %xmm0         # [total, total]

        # scalar tail:  j = (i+1) & -3 .. i   (at most 3 iterations)
        cmpq    %r10, %r9
        jae     .Lstore
.Lscalar:
        vmovsd  (%rsi,%r9,8), %xmm1         # L[i][j]
        vmulsd  (%rdx,%r9,8), %xmm1, %xmm1  # * x[j]
        vaddsd  %xmm1, %xmm0, %xmm0         # sum (lane 0 only is needed)
        incq    %r9
        cmpq    %r10, %r9
        jb      .Lscalar

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)         # y[i] = sum

        addq    %rax, %rsi                  # next row of L
        incq    %r8
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .cfi_endproc
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
