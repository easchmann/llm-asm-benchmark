.globl nrm2
.text
.type nrm2,@function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator (4 doubles) = 0
    xor     %rax, %rax              # i = 0

    mov     %rdi, %rcx
    shr     $2, %rcx                 # number of groups of 4
    test    %rcx, %rcx
    jz      .Lrem

.Lvec:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    dec     %rcx
    jnz     .Lvec

.Lrem:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      # fold high 2 doubles into low 2
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = sum of the two lanes

.Lsloop:
    cmp     %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Lsloop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
.size nrm2,.-nrm2
