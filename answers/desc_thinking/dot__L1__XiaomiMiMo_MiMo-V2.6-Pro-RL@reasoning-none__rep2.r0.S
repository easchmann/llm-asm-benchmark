    .text
    .globl dot
    .type dot, @function
dot:
    .cfi_startproc

    # Check if AVX2 is supported by probing cpuid
    pushq %rbx
    movl $1, %eax
    cpuid
    andl $(1 << 5), %ecx       # ECX bit 5 = AVX
    jz .Lnoavx2
    andl $(1 << 28), %ecx      # check AVX bit
    # For simplicity, also want to re-check with leaf 7 for AVX2
    # But we already have ECX bit 28 (AVX) and bit 5 (FMA). We need CPUID(7)
    movl $7, %eax
    xorl %ecx, %ecx
    cpuid
    testl $(1 << 5), %ebx      # EBX bit 5 = AVX2
    jz .Lnoavx2
    popq %rbx
    jmp .Lavx2

.Lnoavx2:
    popq %rbx
    jmp .Lsse2

/* ==================== AVX2 path ==================== */
.Lavx2:
    vmovsd .Lzero(%rip), %xmm0   # accumulator = 0.0 (scalar, low double)

    cmpq $4, %rdi
    jb .Lavx2_scalar

    # Process 4 doubles (256 bits) at a time
    vmovsd .Lzero(%rip), %xmm2   # high accumulator for 2 pairs
    vmovapd %ymm2, %ymm3         # ymm3 = zeros (8 doubles) - actually we'll accumulate separately
    # Use two ymm accumulators of size 4 doubles
    vxorpd %ymm1, %ymm1, %ymm1   # acc0 (4 doubles)
    vxorpd %ymm2, %ymm2, %ymm2   # acc1 (4 doubles)

    movq %rdi, %r8
    andq $-8, %r8                # multiple of 8
    testq %r8, %r8
    jz .Lavx2_tail4

.Lavx2_loop8:
    vmovupd (%rsi), %ymm3
    vmovupd (%rdx), %ymm4
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    vmovupd 32(%rsi), %ymm3
    vmovupd 32(%rdx), %ymm4
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    addq $64, %rsi
    addq $64, %rdx
    subq $8, %r8
    jnz .Lavx2_loop8

    vaddpd %ymm2, %ymm1, %ymm1

.Lavx2_tail4:
    movq %rdi, %r8
    andq $7, %r8
    cmpq $4, %r8
    jb .Lavx2_tail_scalar

    vmovupd (%rsi), %ymm3
    vmovupd (%rdx), %ymm4
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %r8

.Lavx2_tail_scalar:
    # Horizontal sum ymm1 into xmm0
    vextracti128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd %xmm3, %xmm1, %xmm0

    # Now process remaining r8 doubles (0,1,2,3)
    testq %r8, %r8
    jz .Ldone

.Lavx2_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Lavx2_scalar_loop

    vzeroupper
    ret

.Ldone:
    vzeroupper
    ret

/* ==================== SSE2 path ==================== */
.Lsse2:
    xorpd %xmm0, %xmm0           # acc = 0.0

    cmpq $2, %rdi
    jb .Lsse2_scalar

    movq %rdi, %r8
    andq $-2, %r8                # multiple of 2
    testq %r8, %r8
    jz .Lsse2_scalar

.Lsse2_loop:
    movupd (%rsi), %xmm1
    movupd (%rdx), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $16, %rsi
    addq $16, %rdx
    subq $2, %r8
    jnz .Lsse2_loop

    # Horizontal sum xmm0
    movapd %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd %xmm1, %xmm0

    movq %rdi, %r8
    andq $1, %r8
    jz .Ldone2

.Lsse2_scalar:
    movq %rdi, %r8
    andq $1, %r8
    testq %r8, %r8
    jnz .Lsse2_last1
    ret

.Lsse2_last1:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    ret

.Ldone2:
    ret

    .cfi_endproc
    .size dot, .-dot

    .section .rodata
    .align 8
.Lzero:
    .double 0.0
