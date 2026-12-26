.text
.globl nrm2
.type nrm2, @function

nrm2:
    xorpd %xmm0, %xmm0
    xor %rax, %rax

    cmp $4, %rdi
    jl .Ltail_init

    vxorpd %ymm0, %ymm0, %ymm0
    mov %rdi, %rcx
    and $-4, %rcx

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    cmp %rcx, %rax
    jl .Lloop4

    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.Ltail_init:
.Ltail_loop:
    cmp %rdi, %rax
    jge .Ldone
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Ltail_loop

.Ldone:
    sqrtsd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
