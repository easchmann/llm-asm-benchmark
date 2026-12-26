# double nrm2(long n, const double *x)
# SysV x86-64: n in %rdi, x in %rsi, result in %xmm0

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        pushq   %rbx

        # ---- detect AVX + OS YMM state support ----
        movl    $1, %eax
        cpuid
        andl    $(1<<28 | 1<<27), %ecx
        cmpl    $(1<<28 | 1<<27), %ecx
        jne     .Lsse2
        movl    $0xd, %eax
        xorl    %ecx, %ecx
        xgetbv
        andl    $0x6, %eax
        cmpl    $0x6, %eax
        jne     .Lsse2

        # ============================ AVX path ============================
.Lavx:
        vzeroupper
        vpxor   %ymm2, %ymm2, %ymm2     # acc A (4 doubles)
        vpxor   %ymm3, %ymm3, %ymm3     # acc B (4 doubles)
        xorpd   %xmm5, %xmm5            # tail acc (2 doubles)

        # 8-wide loop
.Lavx_l8:
        cmpq    $8, %rdi
        jl      .Lavx_l4
        vmovupd (%rsi),      %ymm0
        vmovupd 32(%rsi),    %ymm1
        vmulpd  %ymm0, %ymm0, %ymm0
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm3, %ymm3
        addq    $64, %rsi
        subq    $8, %rdi
        jmp     .Lavx_l8

        # 4-wide loop
.Lavx_l4:
        cmpq    $4, %rdi
        jl      .Lavx_tail
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        addq    $32, %rsi
        subq    $4, %rdi

        # 2, then 1
.Lavx_tail:
        cmpq    $2, %rdi
        jl      .Lavx_r1
        vmovupd (%rsi), %xmm0
        vmulpd  %xmm0, %xmm0, %xmm0
        vaddpd  %xmm0, %xmm5, %xmm5
        addq    $16, %rsi
        subq    $2, %rdi
.Lavx_r1:
        cmpq    $1, %rdi
        jl      .Lavx_fin
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm5, %xmm5

.Lavx_fin:
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm2
        vaddpd  %xmm5, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm0
        popq    %rbx
        ret

        # ============================ SSE2 path ============================
        .p2align 4
.Lsse2:
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3
        xorpd   %xmm5, %xmm5

.Lsse2_l4:
        cmpq    $4, %rdi
        jl      .Lsse2_tail
        movupd  (%rsi),   %xmm0
        movupd  16(%rsi), %xmm1
        mulpd   %xmm0, %xmm0
        mulpd   %xmm1, %xmm1
        addpd   %xmm0, %xmm2
        addpd   %xmm1, %xmm3
        addq    $32, %rsi
        subq    $4, %rdi
        jmp     .Lsse2_l4

.Lsse2_tail:
        cmpq    $2, %rdi
        jl      .Lsse2_r1
        movupd  (%rsi), %xmm0
        mulpd   %xmm0, %xmm0
        addpd   %xmm0, %xmm5
        addq    $16, %rsi
        subq    $2, %rdi
.Lsse2_r1:
        cmpq    $1, %rdi
        jl      .Lsse2_fin
        movsd   (%rsi), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm5

.Lsse2_fin:
        addpd   %xmm3, %xmm2
        addpd   %xmm5, %xmm2
        movapd  %xmm2, %xmm3
        unpckhpd %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, %xmm0
        sqrtsd  %xmm0, %xmm0
        popq    %rbx
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
