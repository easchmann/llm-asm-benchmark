.globl trmv
.type trmv, @function
trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */
    test    %rdi, %rdi
    jle     .Lend

    xor     %r8, %r8          /* row index i = 0 */

.Lrow_loop:
    lea     1(%r8), %r10      /* r10 = i + 1 */
    mov     %r10, %r11
    and     $-4, %r11         /* r11 = (i+1) & -4  (multiple of 4) */

    vxorpd  %ymm0, %ymm0, %ymm0   /* clear accumulator */

    xor     %r9, %r9          /* column index j = 0 */
    test    %r11, %r11
    jz      .Lscalar_loop

.Lvec_loop:
    vmovupd (%rsi,%r9,8), %ymm1      /* load 4 elements from L row */
    vmovupd (%rdx,%r9,8), %ymm2      /* load 4 elements from x */
    vmulpd  %ymm2, %ymm1, %ymm1      /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0      /* accumulate */

    add     $4, %r9
    cmp     %r11, %r9
    jl      .Lvec_loop

.Lscalar_loop:
    /* horizontal reduction of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* scalar remainder: j from r11 to i inclusive */
    /* r9 already equals r11 */
.Lscalar:
    cmp     %r10, %r9
    jge     .Lstore

    movsd   (%rsi,%r9,8), %xmm1
    movsd   (%rdx,%r9,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r9
    jmp     .Lscalar

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)      /* y[i] = sum */

    /* advance to next row */
    lea     (%rsi,%rdi,8), %rsi      /* rsi += n * 8 */

    inc     %r8
    cmp     %rdi, %r8
    jl      .Lrow_loop

.Lend:
    vzeroupper
    ret
.size trmv, .-trmv
