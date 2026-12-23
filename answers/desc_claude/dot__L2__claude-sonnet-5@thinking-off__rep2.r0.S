.globl dot
.type dot,@function

dot:
    xorpd   %xmm0, %xmm0        # scalar fallback accumulator
    cmp     $1, %rdi
    jl      .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %rax, %rax

    mov     %rdi, %rcx
    shr     $4, %rcx            # number of 16-element chunks
    test    %rcx, %rcx
    jz      .Ltail_setup

.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmovupd   (%rdx,%rax,8), %ymm6
    vmovupd 32(%rdx,%rax,8), %ymm7
    vmovupd 64(%rdx,%rax,8), %ymm8
    vmovupd 96(%rdx,%rax,8), %ymm9

    vfmadd231pd %ymm6, %ymm2, %ymm0
    vfmadd231pd %ymm7, %ymm3, %ymm1
    vfmadd231pd %ymm8, %ymm4, %ymm0
    vfmadd231pd %ymm9, %ymm5, %ymm1

    add     $16, %rax
    dec     %rcx
    jnz     .Lloop16

    vaddpd  %ymm1, %ymm0, %ymm0

.Ltail_setup:
    mov     %rdi, %rcx
    and     $15, %rcx            # remaining elements count
    shr     $2, %rcx             # number of 4-element chunks
    test    %rcx, %rcx
    jz      .Lscalar_setup

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0
    add     $4, %rax
    dec     %rcx
    jnz     .Lloop4

.Lscalar_setup:
    # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.Lscalar_loop:
    cmp     %rdi, %rax
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    ret

.size dot,.-dot
