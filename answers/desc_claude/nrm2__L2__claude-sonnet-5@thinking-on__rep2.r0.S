.globl nrm2
.text
.type nrm2,@function
nrm2:
    # rdi = n, rsi = x
    xor     %rax, %rax          # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator (4 lanes)

    mov     %rdi, %rdx
    and     $-4, %rdx           # rdx = n rounded down to multiple of 4
    test    %rdx, %rdx
    je      .Lremainder

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    cmp     %rdx, %rax
    jl      .Lloop4

.Lremainder:
    # Horizontal sum of ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalarloop:
    cmp     %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Lscalarloop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
.size nrm2,.-nrm2
