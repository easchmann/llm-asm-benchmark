    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0        # acc = 0
    xor %eax, %eax                    # i = 0
    mov %rdi, %rcx                    # remaining = n

    # Process in chunks of 4 doubles (32 bytes)
    cmp $4, %rcx
    jl  .Ltail

.Lloop:
    vmovupd (%rsi,%rax,8), %ymm1      # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2      # y[i..i+3]
    vmulpd %ymm2, %ymm1, %ymm1        # multiply
    vaddpd %ymm1, %ymm0, %ymm0        # accumulate
    add $4, %rax
    sub $4, %rcx
    cmp $4, %rcx
    jge .Lloop

    # Process remaining elements (0 to 3)
.Ltail:
    vxorpd %xmm3, %xmm3, %xmm3        # scalar accumulator

    test %rcx, %rcx
    jz .Ldone

.Ltail_loop:
    vmovsd (%rsi,%rax,8), %xmm1       # x[i]
    vmulsd (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    inc %rax
    dec %rcx
    jnz .Ltail_loop

.Ldone:
    # Combine vector accumulator with scalar tail accumulator
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0        # xmm0 = low + high
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0        # xmm0 = sum of 4
    vaddsd %xmm3, %xmm0, %xmm0        # add tail
    vzeroupper
    ret
.size dot, .-dot
