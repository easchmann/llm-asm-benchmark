    .text
    .globl dot
    .type dot, @function
dot:
    .cfi_startproc

    # Probe for AVX2 support via CPUID
    pushq %rbx
    pushq %rcx                    # not needed to save, but keep rsp aligned? push rbx only already aligned (rsp%16==8 on entry, push rbx -> 0)
    addq $8, %rsp
    movl $1, %eax
    cpuid
    andl $(1 << 5), %ecx          # ECX bit 5 = AVX
    jz .Lnoavx
    andl $(1 << 28), %ecx         # ECX bit 28 = AVX
    jz .Lnoavx
    movl $7, %eax
    xorl %ecx, %ecx
    cpuid
    testl $(1 << 5), %ebx         # EBX bit 5 = AVX2
    jz .Lnoavx
    popq %rbx
    jmp .Lavx2

.Lnoavx:
    popq %rbx
    jmp .Lsse2

/* ==================== AVX2 path ==================== */
.Lavx2:
    vxorpd %xmm0, %xmm0, %xmm0    # scalar accumulator = 0.0

    cmpq $4, %rdi
    jb .Lavx2_scalar_tail

    vxorpd %ymm1, %ymm1, %ymm1    # acc0
    vxorpd %ymm2, %ymm2, %ymm2    # acc1

    movq %rdi, %r8
    andq $-8, %r8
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
    jb .Lavx2_reduce

    vmovupd (%rsi), %ymm3
    vmovupd (%rdx), %ymm4
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %r8

.Lavx2_reduce:
    # Horizontal sum of ymm1 into xmm0
    vextracti128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd %xmm3, %xmm1, %xmm0

    # r8 doubles remain (0..3)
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

.Lavx2_scalar_tail:
    # n < 4: process entirely with scalar AVX
    vzeroupper
    testq %rdi, %rdi
    jz .Ldone
.Lavx2_scalar_loop2:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lavx2_scalar_loop2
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
    andq $-2, %r8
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

    # Horizontal sum
    movapd %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd %xmm1, %xmm0

    movq %rdi, %r8
    andq $1, %r8
    jz .Lsse2_done

.Lsse2_last1:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0

.Lsse2_done:
    ret

.Lsse2_scalar:
    movq %rdi, %r8
    andq $1, %r8
    testq %r8, %r8
    jz .Lsse2_done
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    ret

    .cfi_endproc
    .size dot, .-dot
