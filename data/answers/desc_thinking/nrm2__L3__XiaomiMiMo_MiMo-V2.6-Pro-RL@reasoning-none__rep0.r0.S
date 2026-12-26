# double nrm2(long n, const double *x)
# SysV x86-64: n in %rdi, x in %rsi, result in %xmm0
#
# Sum-of-squares in multiple lanes; SSE2 or AVX2 selected at runtime via
# CPUID/XGETBV.  No external calls.

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        pushq   %rbx

        # ---- detect AVX + OS XMM/YMM state support ----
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
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5

        cmpq    $8, %rdi
        jl      .Lavx_mid

        # 1..3 element prefix -> align to 32 bytes
        movq    %rsi, %rax
        andq    $24, %rax
        jz      .Lavx_broadcast
        cmpq    $16, %rax
        je      .Lavx_p2
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        addsd   %xmm0, %xmm2
        addq    $8, %rsi
        decq    %rdi
        jmp     .Lavx_broadcast
.Lavx_p2:
        vmovupd (%rsi), %xmm0
        vmulpd  %xmm0, %xmm0, %xmm0
        addpd   %xmm0, %xmm2
        addq    $16, %rsi
        subq    $2, %rdi

.Lavx_broadcast:
        # take low lane of xmm2 (may hold prefix sum), broadcast to all lanes
        movsd   %xmm2, %xmm0
        vxorps  %ymm0, %ymm0, %ymm0
        movsd   %xmm2, %xmm0
        vbroadcastsd %xmm0, %ymm2

        cmpq    $8, %rdi
        jl      .Lavx_mid

        # 32x unrolled aligned loop
        cmpq    $32, %rdi
        jl      .Lavx_l8
.Lavx_l32:
        vmovapd 0*32(%rsi), %ymm0
        vmovapd 1*32(%rsi), %ymm1
        vmulpd  %ymm0, %ymm0, %ymm0
        vmulpd  %ymm1, %ymm1, %ymm1
        vmovapd 2*32(%rsi), %ymm6
        vmovapd 3*32(%rsi), %ymm7
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7
        vmovapd 4*32(%rsi), %ymm8
        vmovapd 5*32(%rsi), %ymm9
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  %ymm9, %ymm9, %ymm9
        vmovapd 6*32(%rsi), %ymm10
        vmovapd 7*32(%rsi), %ymm11
        vmulpd  %ymm10, %ymm10, %ymm10
        vmulpd  %ymm11, %ymm11, %ymm11

        vaddpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm8, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm3, %ymm3
        vaddpd  %ymm10, %ymm4, %ymm4
        vaddpd  %ymm11, %ymm5, %ymm5

        addq    $8*32, %rsi
        subq    $32, %rdi
        cmpq    $32, %rdi
        jge     .Lavx_l32

        cmpq    $8, %rdi
        jl      .Lavx_mid

.Lavx_l8:
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lavx_l8

.Lavx_mid:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        # 0..3 elements left
        testq   %rdi, %rdi
        jz      .Lavx_fin
        cmpq    $2, %rdi
        jl      .Lavx_r1
        vmovupd (%rsi), %xmm0
        vmulpd  %xmm0, %xmm0, %xmm0
        addpd   %xmm0, %xmm2
        addq    $16, %rsi
        subq    $2, %rdi
        testq   %rdi, %rdi
        jz      .Lavx_fin
.Lavx_r1:
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        addsd   %xmm0, %xmm2

.Lavx_fin:
        vextractf128 $1, %ymm2, %xmm3
        addpd   %xmm3, %xmm2           # xmm2 = [a0+a2, a1+a3]
        movapd  %xmm2, %xmm3
        unpckhpd %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, %xmm0
        sqrtsd  %xmm0, %xmm0
        popq    %rbx
        ret

        # ============================ SSE2 path ============================
        .p2align 4
.Lsse2:
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        cmpq    $4, %rdi
        jl      .Lsse2_mid

        # 1 element prefix -> 16B alignment
        testq   $8, %rsi
        jz      .Lsse2_unr
        movsd   (%rsi), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm2
        addq    $8, %rsi
        decq    %rdi
        cmpq    $4, %rdi
        jl      .Lsse2_mid

.Lsse2_unr:
        cmpq    $8, %rdi
        jl      .Lsse2_l4
.Lsse2_l8:
        movapd  0*16(%rsi), %xmm0
        movapd  1*16(%rsi), %xmm1
        movapd  2*16(%rsi), %xmm4
        movapd  3*16(%rsi), %xmm5
        mulpd   %xmm0, %xmm0
        mulpd   %xmm1, %xmm1
        mulpd   %xmm4, %xmm4
        mulpd   %xmm5, %xmm5
        addpd   %xmm0, %xmm2
        addpd   %xmm1, %xmm3
        addpd   %xmm4, %xmm2
        addpd   %xmm5, %xmm3
        addq    $4*16, %rsi
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lsse2_l8
        cmpq    $4, %rdi
        jl      .Lsse2_mid

.Lsse2_l4:
        movupd  (%rsi), %xmm0
        movupd  16(%rsi), %xmm1
        mulpd   %xmm0, %xmm0
        mulpd   %xmm1, %xmm1
        addpd   %xmm0, %xmm2
        addpd   %xmm1, %xmm3
        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lsse2_l4

.Lsse2_mid:
        addpd   %xmm3, %xmm2
        testq   %rdi, %rdi
        jz      .Lsse2_fin
        cmpq    $2, %rdi
        jl      .Lsse2_r1
        movupd  (%rsi), %xmm0
        mulpd   %xmm0, %xmm0
        addpd   %xmm0, %xmm2
        addq    $16, %rsi
        subq    $2, %rdi
        testq   %rdi, %rdi
        jz      .Lsse2_fin
.Lsse2_r1:
        movsd   (%rsi), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm2

.Lsse2_fin:
        movapd  %xmm2, %xmm3
        unpckhpd %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, %xmm0
        sqrtsd  %xmm0, %xmm0
        popq    %rbx
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
