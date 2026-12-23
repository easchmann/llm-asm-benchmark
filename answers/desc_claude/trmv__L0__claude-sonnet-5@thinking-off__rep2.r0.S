/* call-id: 413291 */
.text
.globl trmv
.type trmv, @function

trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8          /* i = 0 */

.Louter:
    xorpd   %xmm0, %xmm0      /* sum = 0.0 */
    xorq    %r9, %r9          /* j = 0 */

    /* row pointer: L + i*n */
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r10   /* r10 = &L[i*n] */

    leaq    1(%r8), %r11      /* count = i+1 */

    /* AVX2 vectorized loop, 4 doubles at a time */
    movq    %r11, %rax
    andq    $-4, %rax         /* rax = count rounded down to multiple of 4 */

    vxorpd  %ymm1, %ymm1, %ymm1  /* accumulator vector */

    xorq    %r9, %r9
.Lvec_loop:
    cmpq    %rax, %r9
    jge     .Lvec_done
    vmovupd (%r10,%r9,8), %ymm2
    vmovupd (%rdx,%r9,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r9
    jmp     .Lvec_loop

.Lvec_done:
    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0, %xmm0

    /* scalar tail */
.Lscalar_loop:
    cmpq    %r11, %r9
    jge     .Lrow_done
    movsd   (%r10,%r9,8), %xmm2
    movsd   (%rdx,%r9,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    jmp     .Lscalar_loop

.Lrow_done:
    movsd   %xmm0, (%rcx,%r8,8)
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Louter

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
