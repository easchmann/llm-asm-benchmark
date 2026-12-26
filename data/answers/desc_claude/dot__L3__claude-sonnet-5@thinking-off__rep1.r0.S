# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
.globl dot
.type dot,@function

dot:
    xorpd   %xmm0, %xmm0        # scalar accumulator
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator (4 doubles)

    xor     %rax, %rax          # index

    mov     %rdi, %rcx
    shr     $2, %rcx            # number of 4-element chunks
    test    %rcx, %rcx
    jz      .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %rax
    dec     %rcx
    jnz     .Lvec_loop

    # horizontal reduce ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0, %xmm0

.Ltail_setup:
    mov     %rdi, %rcx
    and     $3, %rcx             # remaining elements
    test    %rcx, %rcx
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    dec     %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size dot,.-dot
