/* jacobi1d: 2*tsteps half-steps, each reading from one array and writing to the other */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    lea     (,%rdi,2), %rdi          /* rdi = 2*tsteps */

    /* prepare constants */
    vbroadcastsd .Lthree(%rip), %ymm2    /* ymm2 = {3.0,3.0,3.0,3.0} */

    /* compute vector end: r8 = 1 + ((n-2) & -4)  */
    lea     -2(%rsi), %rax
    and     $-4, %eax
    add     $1, %rax
    mov     %rax, %r8

    /* r9 = n-1 */
    lea     -1(%rsi), %r9

.Lhalfstep:
    test    %rdi, %rdi
    jle     .Ldone

    /* ---- vector part: i from 1 to r8-1, step 4 ---- */
    mov     $1, %rax
    cmp     %r8, %rax
    jge     .Lscalar

.Lvecloop:
    /* load src[i-1 .. i+2] */
    vmovupd -8(%rdx,%rax,8), %ymm0
    /* add src[i .. i+3] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    /* add src[i+1 .. i+4] */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    /* divide by 3.0 */
    vdivpd  %ymm2, %ymm0, %ymm0
    /* store to dst */
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r8, %rax
    jl      .Lvecloop

.Lscalar:
    /* scalar part: i until n-1 */
    cmp     %r9, %rax
    jge     .Lnextstep
.Lscalarloop:
    movsd   -8(%rdx,%rax,8), %xmm0   /* src[i-1] */
    addsd   (%rdx,%rax,8), %xmm0     /* + src[i] */
    addsd   8(%rdx,%rax,8), %xmm0    /* + src[i+1] */
    divsd   %xmm2, %xmm0             /* / 3.0 */
    movsd   %xmm0, (%rcx,%rax,8)     /* dst[i] */
    inc     %rax
    cmp     %r9, %rax
    jl      .Lscalarloop

.Lnextstep:
    /* swap arrays */
    xchg    %rdx, %rcx
    dec     %rdi
    jmp     .Lhalfstep

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align  8
.Lthree:
    .double 3.0
    .size   jacobi1d, .-jacobi1d
