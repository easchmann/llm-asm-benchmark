        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 6
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movsd   %xmm0, %xmm13           // alpha
        movsd   %xmm1, %xmm14           // beta

        movq    %rdi, %r12              // n
        movq    %rsi, %r13              // m
        movq    %rdx, %r14              // C
        movq    %rcx, %r15              // A

        xorq    %rbx, %rbx              // i
.Liloop:
        cmpq    %r12, %rbx
        jge     .Ldone

        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r14, %rax, 8), %r8    // pCi

        movq    %rbx, %rax
        imulq   %r13, %rax
        leaq    (%r15, %rax, 8), %r9    // pAi

        xorq    %rbp, %rbp              // j
.Ljloop:
        cmpq    %rbx, %rbp
        jg      .Linext

        movq    %rbp, %rax
        imulq   %r13, %rax
        leaq    (%r15, %rax, 8), %r10   // pAj

        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        movq    %r9,  %rsi
        movq    %r10, %rdx
        movq    %r13, %rcx

        movq    %rcx, %rax
        shrq    $4, %rax
        jz      .Lrem_lt16

.Lk16:
        movupd  (%rsi),     %xmm4
        movupd  16(%rsi),   %xmm5
        movupd  32(%rsi),   %xmm6
        movupd  48(%rsi),   %xmm7
        movupd  64(%rsi),   %xmm8
        movupd  80(%rsi),   %xmm9
        movupd  96(%rsi),   %xmm10
        movupd  112(%rsi),  %xmm11
        movupd  (%rdx),     %xmm12
        mulpd   %xmm12, %xmm4
        movupd  16(%rdx),   %xmm12
        mulpd   %xmm12, %xmm5
        movupd  32(%rdx),   %xmm12
        mulpd   %xmm12, %xmm6
        movupd  48(%rdx),   %xmm12
        mulpd   %xmm12, %xmm7
        movupd  64(%rdx),   %xmm12
        mulpd   %xmm12, %xmm8
        movupd  80(%rdx),   %xmm12
        mulpd   %xmm12, %xmm9
        movupd  96(%rdx),   %xmm12
        mulpd   %xmm12, %xmm10
        movupd  112(%rdx),  %xmm12
        mulpd   %xmm12, %xmm11
        addpd   %xmm4,  %xmm0
        addpd   %xmm5,  %xmm1
        addpd   %xmm6,  %xmm2
        addpd   %xmm7,  %xmm3
        addpd   %xmm8,  %xmm0
        addpd   %xmm9,  %xmm1
        addpd   %xmm10, %xmm2
        addpd   %xmm11, %xmm3
        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rax
        jnz     .Lk16

.Lrem_lt16:
        movq    %rcx, %rax
        andq    $15, %rax
        jz      .Lreduce

.Lk1:
        movsd   (%rsi), %xmm4
        mulsd   (%rdx), %xmm4
        addsd   %xmm4, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Lk1

.Lreduce:
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm0
        movhlps %xmm0, %xmm1
        addsd   %xmm1, %xmm0

        leaq    (%r8, %rbp, 8), %rax
        movsd   (%rax), %xmm1
        mulsd   %xmm14, %xmm1
        mulsd   %xmm13, %xmm0
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%rax)

        incq    %rbp
        jmp     .Ljloop

.Linext:
        incq    %rbx
        jmp     .Liloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   syrk, .-syrk
