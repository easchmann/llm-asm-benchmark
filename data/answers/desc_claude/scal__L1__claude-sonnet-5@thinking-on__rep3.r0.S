.globl scal
.type scal,@function

scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # broadcast a into all 4 lanes

    xorq    %rax, %rax             # rax = current index
    movq    %rdi, %rdx
    shrq    $2, %rdx                # rdx = n / 4
    testq   %rdx, %rdx
    jz      .Lrem_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    decq    %rdx
    jnz     .Lvec_loop

.Lrem_setup:
    movq    %rdi, %rdx
    andq    $3, %rdx                # remaining elements (n % 4)
    testq   %rdx, %rdx
    jz      .Lend

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi,%rax,8)
    incq    %rax
    decq    %rdx
    jnz     .Lscalar_loop

.Lend:
    vzeroupper
.Ldone:
    ret

.size scal,.-scal
