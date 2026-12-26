.globl dot
.type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    xorpd %xmm0, %xmm0          # scalar accumulator fallback
    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator (4 doubles)

    cmp $4, %rdi
    jl .L_tail_init

    mov %rdi, %rcx
    shr $2, %rcx                # number of 4-wide chunks
    xor %rax, %rax               # index counter (in elements)

.L_vec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    add $4, %rax
    dec %rcx
    jnz .L_vec_loop

    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

    jmp .L_tail_loop

.L_tail_init:
    xor %rax, %rax

.L_tail_loop:
    cmp %rdi, %rax
    jge .L_done
    vmovsd (%rsi,%rax,8), %xmm2
    vmovsd (%rdx,%rax,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rax
    jmp .L_tail_loop

.L_done:
    vzeroupper
    ret

.size dot, .-dot
