.section .rodata
.align 32
const_three:
    .double 3.0, 3.0, 3.0, 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    shl     $1, %rdi                /* half-steps = 2 * tsteps */

    /* r9 = n - 1 (end of interior) */
    mov     %rsi, %r9
    dec     %r9

    /* r8 = 1 + ((n - 2) & -4)  (end of vector part) */
    mov     %rsi, %r8
    sub     $2, %r8
    and     $-4, %r8
    inc     %r8

    /* load constant 3.0 into ymm2 (vector) and xmm3 (scalar) */
    vbroadcastsd const_three(%rip), %ymm2
    vmovsd   const_three(%rip), %xmm3

    /* outer loop over half-steps */
.Louter:
    test    %rdi, %rdi
    jz      .Ldone

    /* vectorized inner loop: i from 1 to r8-1, step 4 */
    mov     $1, %rax                /* i = 1 */
.Lvec_loop:
    cmp     %r8, %rax
    jge     .Lscalar_loop

    /* load src[i-1 .. i+2] */
    vmovupd -8(%rdx,%rax,8), %ymm0
    /* load src[i .. i+3] */
    vmovupd (%rdx,%rax,8), %ymm1
    /* load src[i+1 .. i+4] */
    vmovupd 8(%rdx,%rax,8), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    add     $4, %rax
    jmp     .Lvec_loop

/* scalar inner loop: i from rax to r9-1 */
.Lscalar_loop:
    cmp     %r9, %rax
    jge     .Lswap

    /* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
    vmovsd  -8(%rdx,%rax,8), %xmm0      /* src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 /* + src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0 /* + src[i+1] */
    vdivsd  %xmm3, %xmm0, %xmm0         /* / 3.0 */
    vmovsd  %xmm0, (%rcx,%rax,8)        /* dst[i] */

    inc     %rax
    jmp     .Lscalar_loop

/* swap source and destination pointers */
.Lswap:
    xchg    %rdx, %rcx
    dec     %rdi
    jmp     .Louter

.Ldone:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
