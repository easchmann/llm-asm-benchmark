.text
.globl nrm2
.type nrm2,@function

nrm2:
    # rdi = n, rsi = x
    xorpd %xmm0, %xmm0          # scalar accumulator for tail
    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator (4 doubles)

    cmp $4, %rdi
    jl .L_tail_setup

    mov %rdi, %rcx
    shr $2, %rcx                # rcx = n / 4
    xor %rax, %rax               # index counter

.L_vec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $4, %rax
    dec %rcx
    jnz .L_vec_loop

    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

    jmp .L_tail_loop_setup

.L_tail_setup:
    xor %rax, %rax

.L_tail_loop_setup:
    # rax = current index, loop remaining elements scalarly
.L_tail_loop:
    cmp %rdi, %rax
    jge .L_done
    vmovsd (%rsi,%rax,8), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    inc %rax
    jmp .L_tail_loop

.L_done:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
