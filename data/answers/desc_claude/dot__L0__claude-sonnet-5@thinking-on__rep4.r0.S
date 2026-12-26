    .text
    .globl dot
    .type dot, @function

dot:
    /* rdi = n, rsi = x, rdx = y */
    xorpd   %xmm0, %xmm0        /* scalar accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1 /* vector accumulator */

    xorq    %rax, %rax          /* index i = 0 */

    movq    %rdi, %rcx
    andq    $~3, %rcx           /* rcx = n rounded down to multiple of 4 */

    cmpq    $4, %rdi
    jl      .Ltail_setup

.Lvec_loop:
    cmpq    %rcx, %rax
    jge     .Lvec_done

    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $4, %rax
    jmp     .Lvec_loop

.Lvec_done:
    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Ltail_setup:
.Ltail_loop:
    cmpq    %rdi, %rax
    jge     .Ldone

    movsd   (%rsi,%rax,8), %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
