# double nrm2(long n, const double *x)
# Returns ||x||_2. A fast unscaled pass is used when the sum of squares is
# safely in range. Otherwise the vector is rescaled by max|x[i]| to avoid
# overflow and underflow.

        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        # ---------- pass 1: naive sum of squares ----------
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rdi, %rcx
        andq    $-8, %rcx
.Lp1:
        cmpq    %rcx, %rax
        jae     .Lp1_red
        vmovupd   (%rsi,%rax,8), %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm5
        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $8, %rax
        jmp     .Lp1
.Lp1_red:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Lp1_tail:
        cmpq    %rdi, %rax
        jae     .Lp1_chk
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Lp1_tail
.Lp1_chk:
        vucomisd .Lsmall(%rip), %xmm0   # sum < 2^-968 or NaN -> slow path
        jb      .Lslow
        vucomisd .Ldblmax(%rip), %xmm0  # sum > DBL_MAX (inf) -> slow path
        ja      .Lslow
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        # ---------- slow path: find max |x[i]| ----------
.Lslow:
        vmovapd %xmm0, %xmm7            # keep naive sum
        vbroadcastsd .Labsmask(%rip), %ymm3
        vxorpd  %ymm2, %ymm2, %ymm2     # running max
        xorl    %eax, %eax
        movq    %rdi, %rcx
        andq    $-4, %rcx
.Lm1:
        cmpq    %rcx, %rax
        jae     .Lm1_red
        vmovupd (%rsi,%rax,8), %ymm4
        vandpd  %ymm3, %ymm4, %ymm4
        vmaxpd  %ymm2, %ymm4, %ymm2
        addq    $4, %rax
        jmp     .Lm1
.Lm1_red:
        vextractf128 $1, %ymm2, %xmm1
        vmaxpd  %xmm2, %xmm1, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm1
        vmaxsd  %xmm2, %xmm1, %xmm2
.Lm1_tail:
        cmpq    %rdi, %rax
        jae     .Lm1_chk
        vmovsd  (%rsi,%rax,8), %xmm1
        vandpd  %xmm3, %xmm1, %xmm1
        vmaxsd  %xmm2, %xmm1, %xmm2
        incq    %rax
        jmp     .Lm1_tail
.Lm1_chk:
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm2
        jp      .Lret_naive             # NaN max
        je      .Lret_zero              # all zeros
        vucomisd .Ldblmax(%rip), %xmm2
        ja      .Lret_naive             # max is inf -> result inf (or NaN)

        # ---------- scaled pass: sum (x[i]/max)^2 ----------
        vbroadcastsd %xmm2, %ymm6
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Ls1:
        cmpq    %rcx, %rax
        jae     .Ls1_red
        vmovupd (%rsi,%rax,8), %ymm4
        vdivpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        jmp     .Ls1
.Ls1_red:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ls1_tail:
        cmpq    %rdi, %rax
        jae     .Ls1_done
        vmovsd  (%rsi,%rax,8), %xmm1
        vdivsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Ls1_tail
.Ls1_done:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vzeroupper
        ret

.Lret_naive:
        vsqrtsd %xmm7, %xmm7, %xmm0
        vzeroupper
        ret
.Lret_zero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vzeroupper
        ret
        .size   nrm2, .-nrm2

        .section .rodata
        .align  8
.Lsmall:
        .quad   0x0370000000000000      # 2^-968
.Ldblmax:
        .quad   0x7FEFFFFFFFFFFFFF      # DBL_MAX
.Labsmask:
        .quad   0x7FFFFFFFFFFFFFFF

        .section .note.GNU-stack,"",@progbits
