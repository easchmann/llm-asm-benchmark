.globl scal
.text
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1   /* ymm1 = {a,a,a,a} */

    movq    %rdi, %rcx
    shrq    $2, %rcx            /* rcx = n / 4 */
    movq    %rdi, %rdx
    andq    $3, %rdx             /* rdx = n % 4 */

    xorq    %rax, %rax

.Lvec_loop:
    testq   %rcx, %rcx
    jz      .Lvec_done
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jmp     .Lvec_loop

.Lvec_done:
    testq   %rdx, %rdx
    jz      .Lscalar_done

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    decq    %rdx
    jnz     .Lscalar_loop

.Lscalar_done:
    vzeroupper
.Ldone:
    ret
