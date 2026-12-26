.globl dot
.text

dot:
    xorps %xmm0, %xmm0          # scalar accumulator = 0.0
    cmp $8, %rdi
    jl .Lscalar

    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator = 0
    xor %eax, %eax

.Lvector_loop:
    mov %rdi, %rcx
    sub %rax, %rcx
    cmp $8, %rcx
    jl .Lvector_done

    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $8, %rax
    jmp .Lvector_loop

.Lvector_done:
    # Reduce YMM0 to scalar in XMM0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Handle remaining elements
    mov %rdi, %rcx
    sub %rax, %rcx
    je .Ldone

.Lscalar_tail:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %rcx
    jnz .Lscalar_tail
    jmp .Ldone

.Lscalar:
    xor %eax, %eax
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop

.Ldone:
    vzeroupper
    ret
