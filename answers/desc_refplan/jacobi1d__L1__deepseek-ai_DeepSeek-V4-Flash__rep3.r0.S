    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* constant 3.0 in double precision */
    .section .rodata
    .align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0
    .text

jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    shl     $1, %rdi                /* rdi = 2*tsteps (half-steps)   */

    /* compute r8 = 1 + ((n - 2) & -4) -- number of iterations for vector part */
    lea     -2(%rsi), %rax          /* rax = n-2 */
    and     $-4, %rax               /* rax = (n-2) & -4  (multiple of 4) */
    lea     1(%rax), %r8            /* r8 = 1 + ((n-2) & -4)    */
    lea     -1(%rsi), %r9           /* r9 = n-1 (end of interior) */

    /* load constant 3.0 into ymm2 */
    vmovupd .LC0(%rip), %ymm2

.Lhalfstep:
    test    %rdi, %rdi
    jz      .Ldone

    mov     $1, %rax                /* i = 1 */

    /* ---- vector part (4 at a time) ---- */
    cmpq    %r8, %rax
    jge     .Lscalar                /* if i >= r8, skip vector loop */
.Lvector:
    /* source addresses: rdx + 8*rax - 8, rdx + 8*rax, rdx + 8*rax + 8 */
    /* load three overlapping vectors */
    vmovupd -8(%rdx,%rax,8), %ymm0  /* ymm0 = src[i-1..i+2]    */
    vmovupd (%rdx,%rax,8), %ymm1    /* ymm1 = src[i..i+3]      */
    vaddpd  %ymm1, %ymm0, %ymm0     /* ymm0 = src[i-1] + src[i] */
    vmovupd 8(%rdx,%rax,8), %ymm1   /* ymm1 = src[i+1..i+4]    */
    vaddpd  %ymm1, %ymm0, %ymm0     /* ymm0 = (src[i-1]+src[i]+src[i+1]) */
    vdivpd  %ymm2, %ymm0, %ymm0     /* ymm0 = (...) / 3.0      */
    vmovupd %ymm0, (%rcx,%rax,8)    /* store to dst[i..i+3]    */

    add     $4, %rax
    cmpq    %r8, %rax
    jl      .Lvector

    /* ---- scalar part ---- */
.Lscalar:
    cmpq    %r9, %rax
    jge     .Lswap                  /* if i >= n-1, done inner */
.Lscalar_loop:
    /* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
    movsd   -8(%rdx,%rax,8), %xmm0  /* load src[i-1] */
    addsd   (%rdx,%rax,8), %xmm0    /* + src[i] */
    addsd   8(%rdx,%rax,8), %xmm0   /* + src[i+1] */
    divsd   %xmm2, %xmm0            /* / 3.0 */
    movsd   %xmm0, (%rcx,%rax,8)    /* store to dst[i] */
    inc     %rax
    cmpq    %r9, %rax
    jl      .Lscalar_loop

.Lswap:
    /* swap rdx (source) and rcx (destination) */
    xchg    %rdx, %rcx
    dec     %rdi
    jmp     .Lhalfstep

.Ldone:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
