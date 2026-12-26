    .text
    .globl dot
    .type dot, @function
dot:
    # n in rdi, x in rsi, y in rdx
    cmp $4, %rdi
    jl .Ltail_only

    # n >= 4: process 4 doubles per iteration using AVX
    vxorpd %ymm0, %ymm0, %ymm0      # vector accumulator = 0

    # number of elements in the vectorized part: n & ~3
    mov %rdi, %rax
    and $~3, %rax
    # end pointer for x: x + (n & ~3) * 8
    lea (%rsi,%rax,8), %rcx

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rsi                   # 4 doubles forward (32 bytes)
    add $32, %rdx
    cmp %rcx, %rsi
    jne .Lvector_loop

    # Reduce the 4-lane accumulator to a scalar.
    vextractf128 $1, %ymm0, %xmm1   # high lanes -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # low+high (now 2 lanes)
    vpermilpd $1, %xmm0, %xmm1      # swap the two lanes
    vaddsd %xmm1, %xmm0, %xmm0      # final scalar sum

    # Process remaining (n % 4) elements, if any.
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .Ldone

.Ltail_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Ltail_loop
    jmp .Ldone

.Ltail_only:
    # n < 4: scalar loop only
    vxorpd %xmm0, %xmm0, %xmm0      # scalar accumulator = 0
    mov %rdi, %rax
.Ltail_only_loop:
    test %rax, %rax
    jz .Ldone
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jmp .Ltail_only_loop

.Ldone:
    vzeroupper                      # clear upper halves of YMM regs
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
