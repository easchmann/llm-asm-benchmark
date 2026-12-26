.globl dot
.text
dot:
    xor    %rax, %rax          # index counter
    vxorpd %ymm0, %ymm0, %ymm0 # accumulator

    mov    %rdi, %rcx
    shr    $2, %rcx            # number of 4-element blocks
    test   %rcx, %rcx
    jz     .Lrem

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    dec     %rcx
    jnz     .Lloop4

.Lrem:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar:
    cmp     %rax, %rdi
    je      .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
