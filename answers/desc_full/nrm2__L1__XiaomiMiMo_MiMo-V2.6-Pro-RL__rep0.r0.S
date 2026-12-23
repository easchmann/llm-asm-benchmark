        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:                                   # rdi = n (long), rsi = x (const double *)
        pushq   %rbx                    # CPUID clobbers RBX
        testq   %rdi, %rdi              # n <= 0 -> return 0.0
        jle     .Lzero
        cmpq    $32, %rdi               # tiny vectors: skip the CPUID checks
        jb      .Lsse2

        xorl    %eax, %eax              # highest supported basic leaf
        cpuid
        cmpl    $7, %eax
        jb      .Lsse2

        movl    $1, %eax                # CPUID.1: AVX (28) and OSXSAVE (27)
        cpuid
        movl    %ecx, %edx
        andl    $0x18000000, %edx
        cmpl    $0x18000000, %edx
        jne     .Lsse2

        xorl    %ecx, %ecx              # XCR0: XMM + YMM state enabled by the OS
        xgetbv
        andl    $6, %eax
        cmpl    $6, %eax
        jne     .Lsse2

        movl    $7, %eax                # CPUID.7.0: AVX2 (EBX bit 5)
        xorl    %ecx, %ecx
        cpuid
        testl   $32, %ebx
        jz      .Lsse2

# ------------------------------- AVX2 core: 16 doubles per iteration --------
        vxorpd  %ymm0, %ymm0, %ymm0     # a0
        vxorpd  %ymm1, %ymm1, %ymm1     # a1
        vxorpd  %ymm2, %ymm2, %ymm2     # a2
        vxorpd  %ymm3, %ymm3, %ymm3     # a3

        movq    %rsi, %r8               # walking pointer
        movq    %rdi, %rax
        andq    $-16, %rax              # elements handled by the bulk loop
        jz      .Lavx2_tail
        leaq    (%rsi,%rax,8), %r9      # end of the bulk loop

        .p2align 4
.Lavx2_bulk:
        vmovupd (%r8), %ymm4            # x[i .. i+1]  [i .. i+3]
        vmovupd 32(%r8), %ymm5
        vmovupd 64(%r8), %ymm6
        vmovupd 96(%r8), %ymm7
        vmulpd  %ymm4, %ymm4, %ymm4     # x*x
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %r8
        cmpq    %r9, %r8
        jb      .Lavx2_bulk

.Lavx2_tail:
        vxorpd  %xmm8, %xmm8, %xmm8     # leftover elements, kept in a separate register
        movq    %rdi, %rax
        andq    $15, %rax               # n % 16
        jz      .Lavx2_reduce
.Lavx2_tail_loop:
        vmovsd  (%r8), %xmm4            # one double at a time
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %r8
        decq    %rax
        jnz     .Lavx2_tail_loop

.Lavx2_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0     # add the four accumulator vectors
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   # add the two halves
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm8, %xmm0, %xmm0     # plus the leftovers
        vunpckhpd %xmm0, %xmm0, %xmm1   # add the last two lanes
        vaddsd  %xmm1, %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt(sum)
        vzeroupper
        popq    %rbx
        ret

# ------------------------------- SSE2 core: 8 doubles per iteration ---------
        .p2align 4
.Lsse2:
        pxor    %xmm0, %xmm0            # a0
        pxor    %xmm1, %xmm1            # a1
        pxor    %xmm2, %xmm2            # a2
        pxor    %xmm3, %xmm3            # a3

        movq    %rsi, %r8               # walking pointer
        movq    %rdi, %rax
        andq    $-8, %rax               # elements handled by the bulk loop
        jz      .Lsse2_tail
        leaq    (%rsi,%rax,8), %r9      # end of the bulk loop

        .p2align 4
.Lsse2_bulk:
        movupd  (%r8), %xmm4            # two doubles each
        movupd  16(%r8), %xmm5
        movupd  32(%r8), %xmm6
        movupd  48(%r8), %xmm7
        mulpd   %xmm4, %xmm4            # x*x
        mulpd   %xmm5, %xmm5
        mulpd   %xmm6, %xmm6
        mulpd   %xmm7, %xmm7
        addpd   %xmm4, %xmm0
        addpd   %xmm5, %xmm1
        addpd   %xmm6, %xmm2
        addpd   %xmm7, %xmm3
        addq    $64, %r8
        cmpq    %r9, %r8
        jb      .Lsse2_bulk

.Lsse2_tail:
        movq    %rdi, %rax
        andq    $7, %rax                # n % 8
        jz      .Lsse2_reduce
.Lsse2_tail_loop:
        movsd   (%r8), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm0
        addq    $8, %r8
        decq    %rax
        jnz     .Lsse2_tail_loop

.Lsse2_reduce:
        addpd   %xmm1, %xmm0            # add the four accumulator vectors
        addpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        movhlps %xmm0, %xmm1            # add the two lanes
        addsd   %xmm1, %xmm0
        sqrtsd  %xmm0, %xmm0            # sqrt(sum)
        popq    %rbx
        ret

.Lzero:
        xorpd   %xmm0, %xmm0            # return 0.0
        popq    %rbx
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
