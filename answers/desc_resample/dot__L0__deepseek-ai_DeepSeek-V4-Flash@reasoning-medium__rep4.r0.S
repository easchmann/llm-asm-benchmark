    .text
    .globl dot
dot:
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rdi, %rax
    mov %rdi, %rcx
    shr $2, %rax
    and $3, %ecx
    xor %r8, %r8
    test %rax, %rax
    jz  .Lremainder
.Lvector_loop:
    vmovupd (%rsi,%r8,8), %ymm1
    vmovupd (%rdx,%r8,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %r8
    dec %rax
    jnz .Lvector_loop
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lremainder:
    test %ecx, %ecx
    jz  .Ldone
.Lrem_loop:
    movsd (%rsi,%r8,8), %xmm1
    mulsd (%rdx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    dec %ecx
    jnz .Lrem_loop
.Ldone:
    vzeroupper
    ret
