.globl dot
.text
dot:
    /* rdi = n, rsi = x, rdx = y */
    xorpd   %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1

    cmp     $4, %rdi
    jl      .Ltail_init

    xor     %rax, %rax
    mov     %rdi, %rcx
    shr     $2, %rcx          /* number of 4-wide chunks */

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $4, %rax
    dec     %rcx
    jnz     .Lloop4

    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm0
    haddpd  %xmm0, %xmm0

    jmp     .Ltail_loop_setup

.Ltail_init:
    xor     %rax, %rax

.Ltail_loop_setup:
    mov     %rdi, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      .Ldone

.Ltail_loop:
    movsd   (%rsi,%rax,8), %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    inc     %rax
    dec     %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
