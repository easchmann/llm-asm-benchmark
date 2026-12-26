.text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # returns dot product in xmm0

    xor %eax, %eax              # i = 0
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator for 4‑vector lanes

    # number of 4‑element groups
    mov %rdi, %rcx
    shr $2, %rcx
    je .Lskip_main

.Lmain_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    dec %rcx
    jnz .Lmain_loop

.Lskip_main:
    # horizontally reduce ymm0 to a scalar double in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of all 4‑vector products

    # handle remaining (n % 4) elements
    mov %rdi, %rcx
    and $3, %rcx
    jz .Ldone

.Lrem_loop:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %rcx
    jnz .Lrem_loop

.Ldone:
    vzeroupper
    ret
.size dot, .-dot
