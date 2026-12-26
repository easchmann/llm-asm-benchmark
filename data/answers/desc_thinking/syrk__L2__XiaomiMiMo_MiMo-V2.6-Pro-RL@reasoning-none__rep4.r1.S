        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 6
syrk:
        // System V AMD64: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              // n
        movq    %rsi, %r15              // m
        movq    %rdx, %r12              // C
        movq    %rcx, %r13              // A
        vmovsd  %xmm0, %xmm8            // alpha (scalar)
        vmovsd  %xmm1, %xmm9            // beta  (scalar)

        xorq    %rbx, %rbx              // i = 0
.Lrow:
        cmpq    %r14, %rbx
        jge     .Lend

        // pC_i = C + i*n*8
        movq    %rbx, %rax
        imulq   %r14, %rax
        leaq    (%r12, %rax, 8), %r8

        // pA_i = A + i*m*8
        movq    %rbx, %rax
        imulq   %r15, %rax
        leaq    (%r13, %rax, 8), %r9

        xorq    %rdi, %rdi              // j = 0
.Lcol:
        cmpq    %rbx, %rdi
        jg      .Lrowend

        // pA_j = A + j*m*8
        movq    %rdi, %rax
        imulq   %r15, %rax
        leaq    (%r13, %rax, 8), %r10

        // dot = sum_k A[i,k]*A[j,k]
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r9,  %rsi              // pAi
        movq    %r10, %rdx              // pAj
        movq    %r15, %rcx              // m

        // 16 doubles per iteration (unrolled 4x)
        movq    %rcx, %rax
        shrq    $4, %rax
        jz      .Lrem8

.Lmain16:
        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmovupd 64(%rsi), %ymm6
        vmovupd 96(%rsi), %ymm7
        vmovupd (%rdx), %ymm12
        vmovupd 32(%rdx), %ymm13
        vmovupd 64(%rdx), %ymm14
        vmovupd 96(%rdx), %ymm15
        vmulpd  %ymm4, %ymm12, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm13, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm6, %ymm14, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm15, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rax
        jnz     .Lmain16

.Lrem8:
        movq    %rcx, %rax
        andq    $15, %rax
        shrq    $3, %rax
        jz      .Lrem1
        vmovupd (%rsi), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx

.Lrem1:
        movq    %rcx, %rax
        andq    $7, %rax
        jz      .Lreduce
.Lscalar:
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Lscalar

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vhaddpd %ymm0, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     // xmm0[0] = dot

        // C[i,j] = alpha*dot + beta*C[i,j]
        leaq    (%r8, %rdi, 8), %rax
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm9, %xmm1, %xmm1      // beta * C[i,j]
        vmulsd  %xmm8, %xmm0, %xmm0      // alpha * dot
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)

        incq    %rdi
        jmp     .Lcol

.Lrowend:
        incq    %rbx
        jmp     .Lrow

.Lend:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk
