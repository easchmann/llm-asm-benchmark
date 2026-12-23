        .text
        .globl  bicg
        .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   s = A^T r   (m elements),    q = A p   (n elements)
#
# A is n x m, row-major: A[i*m + j].
#
# Execution strategy: columns of A are processed in blocks of 24.  For every
# block the 24 accumulators for s are kept in ymm8..ymm13 across all rows and
# are written to memory only once per block, and the 24 p values of the block
# are held in ymm0..ymm5, so the inner loop touches only one row of A at a
# time while updating both outputs.  The remaining (m % 24) columns are
# handled by a small tail loop.

bicg:
        movq    8(%rsp), %r15           # r (7th argument)

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %rbx              # A column-block cursor
        movq    %rdi, %r13              # m
        movq    %rsi, %r12              # n
        movq    %rcx, %rbp              # s column-block cursor
        movq    %r8,  %r14              # q
        # r9  = p column-block cursor
        # r15 = r

        # s and q are undefined on entry: clear them so that the tail loop
        # may use "+=".
        cld
        xorl    %eax, %eax
        movq    %r14, %rdi
        movq    %r12, %rcx
        rep     stosq                   # zero q[0 .. n)
        movq    %rbp, %rdi
        movq    %r13, %rcx
        rep     stosq                   # zero s[0 .. m)

        movq    %r13, %rax              # divide m by 24
        xorl    %edx, %edx
        movl    $24, %ecx
        divq    %rcx                    # rax = number of full blocks
        movq    %rdx, %r8               # r8 = t = m % 24 (tail columns)
        testq   %rax, %rax
        jz      .Ltail
        movq    %rax, %rsi              # blocks left

        .p2align 5
.Lblock:
        # p of this column block -> ymm0..ymm5
        vmovupd 0(%r9),   %ymm0
        vmovupd 32(%r9),  %ymm1
        vmovupd 64(%r9),  %ymm2
        vmovupd 96(%r9),  %ymm3
        vmovupd 128(%r9), %ymm4
        vmovupd 160(%r9), %ymm5

        # s accumulators for the 24 columns of the block
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13

        movq    %rbx, %rdx              # A pointer, row 0 of this block
        xorl    %eax, %eax              # i = 0

        .p2align 5
.Lrow:
        vbroadcastsd (%r15,%rax,8), %ymm14   # r[i]
        vxorpd  %ymm15, %ymm15, %ymm15       # q[i] partial accumulator

        vmovupd 0(%rdx), %ymm6
        vmulpd  %ymm14, %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm8, %ymm8
        vmulpd  %ymm0,  %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm15, %ymm15

        vmovupd 32(%rdx), %ymm6
        vmulpd  %ymm14, %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm9, %ymm9
        vmulpd  %ymm1,  %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm15, %ymm15

        vmovupd 64(%rdx), %ymm6
        vmulpd  %ymm14, %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm10, %ymm10
        vmulpd  %ymm2,  %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm15, %ymm15

        vmovupd 96(%rdx), %ymm6
        vmulpd  %ymm14, %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm11, %ymm11
        vmulpd  %ymm3,  %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm15, %ymm15

        vmovupd 128(%rdx), %ymm6
        vmulpd  %ymm14, %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm12, %ymm12
        vmulpd  %ymm4,  %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm15, %ymm15

        vmovupd 160(%rdx), %ymm6
        vmulpd  %ymm14, %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm13, %ymm13
        vmulpd  %ymm5,  %ymm6, %ymm7
        vaddpd  %ymm7,  %ymm15, %ymm15

        # horizontal sum of ymm15 added to q[i]
        vextractf128 $1, %ymm15, %xmm6
        vaddpd  %xmm15, %xmm6, %xmm6
        vshufpd $1, %xmm6, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  (%r14,%rax,8), %xmm6, %xmm7
        vmovsd  %xmm7, (%r14,%rax,8)

        leaq    (%rdx,%r13,8), %rdx     # next row of A
        incq    %rax
        cmpq    %r12, %rax
        jb      .Lrow

        # finish the block: s[j0 .. j0+24) = accumulated value
        vmovupd %ymm8,   0(%rbp)
        vmovupd %ymm9,   32(%rbp)
        vmovupd %ymm10,  64(%rbp)
        vmovupd %ymm11,  96(%rbp)
        vmovupd %ymm12,  128(%rbp)
        vmovupd %ymm13,  160(%rbp)

        addq    $192, %rbx              # next column block of A
        addq    $192, %r9               # next column block of p
        addq    $192, %rbp              # next column block of s
        decq    %rsi
        jnz     .Lblock

.Ltail:
        testq   %r8, %r8
        jz      .Ldone
        movq    %rbx, %rdx              # A row: first unfinished column
        movq    %r8, %rsi
        andq    $-4, %rsi               # end of the 4-wide part
        xorl    %eax, %eax              # i = 0

        .p2align 5
.Ltrow:
        vbroadcastsd (%r15,%rax,8), %ymm14   # r[i]
        vxorpd  %ymm15, %ymm15, %ymm15
        vxorpd  %ymm13, %ymm13, %ymm13       # scalar q partial accumulator
        xorl    %r11d, %r11d                 # j - j0

        cmpq    %rsi, %r11
        jae     .Ltscal

        .p2align 4
.Ltvec:
        vmovupd (%rdx,%r11,8), %ymm0
        vmovupd (%r9,%r11,8),  %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm15, %ymm15
        vmulpd  %ymm14, %ymm0, %ymm3
        vmovupd (%rbp,%r11,8), %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rbp,%r11,8)
        addq    $4, %r11
        cmpq    %rsi, %r11
        jb      .Ltvec

.Ltscal:
        cmpq    %r8, %r11
        jae     .Ltsum

        .p2align 4
.Ltscalar:
        vmovsd  (%rdx,%r11,8), %xmm0
        vmovsd  (%r9,%r11,8),  %xmm1
        vmulsd  %xmm1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm13, %xmm13
        vmulsd  %xmm14, %xmm0, %xmm3
        vaddsd  (%rbp,%r11,8), %xmm3, %xmm4
        vmovsd  %xmm4, (%rbp,%r11,8)
        incq    %r11
        cmpq    %r8, %r11
        jb      .Ltscalar

.Ltsum:
        vextractf128 $1, %ymm15, %xmm6
        vaddpd  %xmm15, %xmm6, %xmm6
        vshufpd $1, %xmm6, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm13, %xmm6, %xmm6
        vaddsd  (%r14,%rax,8), %xmm6, %xmm7
        vmovsd  %xmm7, (%r14,%rax,8)

        leaq    (%rdx,%r13,8), %rdx
        incq    %rax
        cmpq    %r12, %rax
        jb      .Ltrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   bicg, .-bicg
