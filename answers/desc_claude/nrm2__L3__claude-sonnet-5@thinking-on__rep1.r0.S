.globl nrm2
.text
.p2align 4
nrm2:
    # rdi = n, rsi = x
    xor     %r9, %r9              # index = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator (4 lanes)

    mov     %rdi, %rcx             # rcx = n
    cmp     $4, %rcx
    jl      .Lremainder

    mov     %rcx, %r8
    shr     $2, %r8                # r8 = n / 4

.Lloop4:
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    dec     %r8
    jnz     .Lloop4

.Lremainder:
    # Horizontal-sum the 4 lanes in ymm0 into the low double of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lrem_loop:
    cmp     %rcx, %r9
    jge     .Ldone
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .Lrem_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
