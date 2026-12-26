.text
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    xor     %rax, %rax          # rax = index i = 0
    mov     %rdi, %rcx          # rcx = n
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator (4 doubles)

    mov     %rcx, %r8
    shr     $2, %r8             # r8 = n / 4
    test    %r8, %r8
    jz      .Lremainder

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    dec     %r8
    jnz     .Lloop4

.Lremainder:
    # Horizontal-sum ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.Lscalar_loop:
    cmp     %rax, %rcx
    je      .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
