# double nrm2(long n, const double *x)
# Returns sqrt(sum x[i]^2).
# Fast path: plain sum of squares.
# If that sum overflows or is very small, a scaled two-pass method is used.
# NaN in the input propagates to the result.

        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorl    %eax, %eax

        # ---- fast path: 16 elements per iteration ----
        movq    %rdi, %rdx
        andq    $-16, %rdx
        jz      .Lf4_setup
.Lf16:
        vmovupd   (%rsi,%rax,8), %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm5
        vmovupd 64(%rsi,%rax,8), %ymm6
        vmovupd 96(%rsi,%rax,8), %ymm7
        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $16, %rax
        cmpq    %rdx, %rax
        jb      .Lf16

.Lf4_setup:
        movq    %rdi, %rdx
        andq    $-4, %rdx
        cmpq    %rdx, %rax
        jae     .Lf_reduce
.Lf4:
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Lf4

.Lf_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        cmpq    %rdi, %rax
        jae     .Lf_check
.Lf1:
        vmovsd  (%rsi,%rax,8), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lf1

.Lf_check:
        vucomisd .Ltiny(%rip), %xmm0
        jp      .Lf_done                # NaN -> propagate
        jb      .Lslow                  # too small (or zero): rescale
        vucomisd .Linf(%rip), %xmm0
        je      .Lslow                  # overflow: rescale
.Lf_done:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        # ---- slow path: find max |x[i]| ----
.Lslow:
        vbroadcastsd .Labsmask(%rip), %ymm7
        vxorpd  %ymm0, %ymm0, %ymm0     # running max
        xorl    %eax, %eax
        movq    %rdi, %rdx
        andq    $-4, %rdx
        jz      .Lm_reduce
.Lm4:
        vandpd  (%rsi,%rax,8), %ymm7, %ymm4
        vmaxpd  %ymm0, %ymm4, %ymm0
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Lm4
.Lm_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vmaxpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        cmpq    %rdi, %rax
        jae     .Lm_done
.Lm1:
        vmovsd  (%rsi,%rax,8), %xmm4
        vandpd  %xmm7, %xmm4, %xmm4
        vmaxsd  %xmm0, %xmm4, %xmm0
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lm1
.Lm_done:
        # xmm0 = max |x|
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        je      .Lret_max               # all zero -> 0
        vucomisd .Linf(%rip), %xmm0
        je      .Lret_max               # infinite element -> inf

        vmovsd  .Lone(%rip), %xmm6
        vdivsd  %xmm0, %xmm6, %xmm6     # scale = 1/max
        vbroadcastsd %xmm6, %ymm6
        vmovapd %xmm0, %xmm8            # save max

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %eax, %eax
        movq    %rdi, %rdx
        andq    $-8, %rdx
        jz      .Ls4_setup
.Ls8:
        vmulpd    (%rsi,%rax,8), %ymm6, %ymm4
        vmulpd  32(%rsi,%rax,8), %ymm6, %ymm5
        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $8, %rax
        cmpq    %rdx, %rax
        jb      .Ls8
.Ls4_setup:
        movq    %rdi, %rdx
        andq    $-4, %rdx
        cmpq    %rdx, %rax
        jae     .Ls_reduce
.Ls4:
        vmulpd  (%rsi,%rax,8), %ymm6, %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Ls4
.Ls_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        cmpq    %rdi, %rax
        jae     .Ls_done
.Ls1:
        vmulsd  (%rsi,%rax,8), %xmm6, %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ls1
.Ls_done:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vzeroupper
        ret

.Lret_max:
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .rodata
        .align  8
.Ltiny:
        .quad   0x0370000000000000      # 2^-968
.Linf:
        .quad   0x7ff0000000000000
.Labsmask:
        .quad   0x7fffffffffffffff
.Lone:
        .quad   0x3ff0000000000000

        .section .note.GNU-stack,"",@progbits
