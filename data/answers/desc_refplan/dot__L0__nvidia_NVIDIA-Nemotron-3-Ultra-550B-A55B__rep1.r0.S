.text
.globl dot
.type dot, @function

dot:
    /* rdi = n, rsi = x, rdx = y */
    vxorpd   %ymm0, %ymm0, %ymm0        /* clear vector accumulator (4 lanes) */
    xorq     %rcx, %rcx                 /* i = 0 */

    /* compute n & -4 for vector loop bound */
    movq     %rdi, %rax
    andq     $-4, %rax                  /* rax = n rounded down to multiple of 4 */

.Lvec_loop:
    cmpq     %rax, %rcx
    jae      .Lvec_done

    /* load 4 doubles from x and y */
    vmovupd  (%rsi,%rcx,8), %ymm1       /* load x[i..i+3] */
    vmulpd   (%rdx,%rcx,8), %ymm1, %ymm1 /* multiply by y[i..i+3] */
    vaddpd   %ymm1, %ymm0, %ymm0        /* accumulate */

    addq     $4, %rcx                   /* i += 4 */
    jmp      .Lvec_loop

.Lvec_done:
    /* reduce ymm0 (4 lanes) to xmm0 (low lane) */
    vextractf128 $1, %ymm0, %xmm1       /* upper 128 bits -> xmm1 */
    vaddpd   %xmm1, %xmm0, %xmm0        /* add upper to lower (now 2 lanes in xmm0) */
    vhaddpd  %xmm0, %xmm0, %xmm0        /* horizontal add: sum the two lanes -> low lane */

    /* scalar loop for remainder elements */
.Lscalar_loop:
    cmpq     %rdi, %rcx
    jae      .Ldone

    vmovsd   (%rsi,%rcx,8), %xmm1       /* load x[i] */
    vmulsd   (%rdx,%rcx,8), %xmm1, %xmm1 /* multiply by y[i] */
    vaddsd   %xmm1, %xmm0, %xmm0        /* accumulate */

    incq     %rcx
    jmp      .Lscalar_loop

.Ldone:
    vzeroupper                          /* clear upper halves of ymm registers */
    ret

.size dot, .-dot
