.globl dot
.text
.type dot,@function

dot:
    /* rdi = n, rsi = x, rdx = y */
    xorpd   %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1

    cmp     $4, %rdi
    jl      .Ltail_init

    mov     %rdi, %rcx
    shr     $2, %rcx        /* number of 4-element chunks */
    xor     %rax, %rax

.Lmain_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1
    add     $4, %rax
    dec     %rcx
    jnz     .Lmain_loop

    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

    jmp     .Ltail_loop_setup

.Ltail_init:
    xor     %rax, %rax

.Ltail_loop_setup:
    /* rax = current index, process remaining elements one at a time */
.Ltail_loop:
    cmp     %rdi, %rax
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    inc     %rax
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size dot,.-dot
