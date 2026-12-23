.globl dot
.text
.p2align 4
dot:
    /* rdi = n, rsi = x, rdx = y */
    xorpd   %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1

    cmp     $4, %rdi
    jl      .Ltail_setup

    mov     %rdi, %rcx
    shr     $2, %rcx          /* rcx = n / 4 */
    xor     %rax, %rax        /* index counter */

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $4, %rax
    dec     %rcx
    jnz     .Lvec_loop

    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    haddpd  %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Ltail_setup:
    mov     %rdi, %rcx
    and     $3, %rcx          /* remaining elements */
    /* rax already holds number processed by vector loop (0 if none) */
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
