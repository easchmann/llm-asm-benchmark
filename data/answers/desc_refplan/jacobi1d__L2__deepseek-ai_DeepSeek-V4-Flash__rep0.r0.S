    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* constants */
    .section .rodata
    .align 32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0

    .text
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    lea  (,%rdi,2), %rdi          /* rdi = 2 * tsteps */

    /* load 3.0 into ymm2 */
    vbroadcastsd .Lthree(%rip), %ymm2

    /* r8 = 1 + ((n-2) & -4) – end of vector loop (first interior unaligned) */
    lea  -2(%rsi), %rax           /* n - 2 */
    and  $-4, %rax                /* keep multiple of 4 */
    add  $1, %rax                 /* r8 = 1 + ((n-2)&-4) */
    mov  %rax, %r8

    /* r9 = n - 1 */
    lea  -1(%rsi), %r9

.Lhalfstep:
    /* if rdi == 0, done */
    test %rdi, %rdi
    jz   .Ldone

    /* --- vector part --- */
    mov  $1, %rax                 /* i = 1 */
.Lvector:
    cmp  %r8, %rax
    jge  .Lscalar

    /* load src[i-1..i+2] */
    mov  %rdx, %rsi
    lea  (%rdx,%rax,8), %rsi
    sub  $8, %rsi                 /* address of src[i-1] */
    vmovupd (%rsi), %ymm0

    /* load src[i..i+3] */
    vmovupd (%rdx,%rax,8), %ymm1

    /* add */
    vaddpd %ymm1, %ymm0, %ymm0

    /* load src[i+1..i+4] */
    lea  8(%rdx,%rax,8), %rsi
    vmovupd (%rsi), %ymm1

    /* add */
    vaddpd %ymm1, %ymm0, %ymm0

    /* divide by 3.0 */
    vdivpd %ymm2, %ymm0, %ymm0

    /* store to dst[i..i+3] */
    vmovupd %ymm0, (%rcx,%rax,8)

    add  $4, %rax
    jmp  .Lvector

.Lscalar:
    cmp  %r9, %rax
    jge  .Lswap

    /* scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
    movsd -8(%rdx,%rax,8), %xmm0
    addsd (%rdx,%rax,8), %xmm0
    addsd 8(%rdx,%rax,8), %xmm0
    divsd %xmm2, %xmm0            /* only lower double of ymm2 used */
    movsd %xmm0, (%rcx,%rax,8)

    inc  %rax
    jmp  .Lscalar

.Lswap:
    /* swap rdx and rcx */
    xchg %rdx, %rcx
    dec  %rdi
    jmp  .Lhalfstep

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
