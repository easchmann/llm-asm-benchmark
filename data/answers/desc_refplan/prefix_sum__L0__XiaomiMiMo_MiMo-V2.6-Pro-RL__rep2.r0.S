# prefix_sum(long n, const long *a, long *out)

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        vpxor   %ymm0, %ymm0, %ymm0        # ymm0 = broadcast of running sum = 0
        xorl    %ecx, %ecx                  # i = 0

        .p2align 4
.Ltst:
        # fast path while n - i >= 8
        movq    %rdi, %rax
        subq    %rcx, %rax
        cmpq    $8, %rax
        jb      .Ltail

        # ---- a[i .. i+3] ----
        vmovdqu (%rsi,%rcx,8), %ymm1        # x0..x3
        vpslldq $8, %ymm1, %ymm2            # [0,x0, 0,x2]
        vpaddq  %ymm1, %ymm2, %ymm1         # [x0, x0+x1, x2, x2+x3]
        vpermq  $0x55, %ymm1, %ymm2         # broadcast x0+x1
        vperm2i128 $0x18, %ymm2, %ymm2, %ymm2   # keep only upper two lanes
        vpaddq  %ymm1, %ymm2, %ymm1         # inclusive prefix of the 4 values
        vpaddq  %ymm0, %ymm1, %ymm1         # add the previous running sum
        vmovdqu %ymm1, (%rdx,%rcx,8)        # out[i .. i+3]
        vpermq  $0xff, %ymm1, %ymm0         # running sum = new total

        # ---- a[i+4 .. i+7] ----
        vmovdqu 32(%rsi,%rcx,8), %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm1, %ymm2, %ymm1
        vpermq  $0x55, %ymm1, %ymm2
        vperm2i128 $0x18, %ymm2, %ymm2, %ymm2
        vpaddq  %ymm1, %ymm2, %ymm1
        vpaddq  %ymm0, %ymm1, %ymm1
        vmovdqu %ymm1, 32(%rdx,%rcx,8)
        vpermq  $0xff, %ymm1, %ymm0

        addq    $8, %rcx
        jmp     .Ltst

        # ---- last few elements, plus the whole array when n < 8 ----
.Ltail:
        vmovq   %xmm0, %rax                 # running sum as a scalar
        .p2align 4
.Lsclr:
        cmpq    %rdi, %rcx
        jae     .Ldone
        movq    (%rsi,%rcx,8), %r8
        addq    %r8, %rax
        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        jmp     .Lsclr

.Ldone:
        vzeroupper
        ret
        .size prefix_sum, .-prefix_sum
