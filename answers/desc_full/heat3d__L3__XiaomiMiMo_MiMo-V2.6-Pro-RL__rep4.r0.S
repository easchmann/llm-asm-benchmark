/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n x n arrays; element (i,j,k) lives at index (i*n + j)*n + k
 * (last index fastest).  Each of the tsteps sweeps:
 *     B := A + 0.125 * (d2/di2 + d2/dj2 + d2/dk2) of A   (interior points)
 *     A := B + 0.125 * (d2/di2 + d2/dj2 + d2/dk2) of B   (interior points)
 * with the second difference along one axis being (neighbour- - 2*point + neighbour+).
 * Boundaries are never written.
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 * Uses AVX (256-bit) for the k-direction, SSE2/AVX scalars for the tail.
 */

    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    sub     $16, %rsp              /* 0(%rsp) = src base, 8(%rsp) = dst base */

    cmp     $1, %rdi               /* tsteps <= 0 -> nothing to do */
    jl      .Ldone
    cmp     $3, %rsi               /* n < 3 -> no interior points */
    jl      .Ldone

    lea     0(,%rsi,8), %r10       /* r10 = row   = 8*n        */
    mov     %rsi, %rax
    imul    %rsi, %rax             /* n*n                      */
    lea     0(,%rax,8), %r11       /* r11 = plane = 8*n*n      */
    lea     -2(%rsi), %rsi         /* rsi = N = n-2            */

    add     %rdi, %rdi             /* rdi = 2*tsteps sweeps    */
    mov     %rdx, (%rsp)           /* src = A                  */
    mov     %rcx, 8(%rsp)          /* dst = B                  */

    vmovupd .LC0(%rip), %ymm7      /* 0.125 x 4                */

    .p2align 4
.Lsweep:
    /* pointers for the first point (i,j,k) = (1,1,1)                */
    mov     (%rsp), %r12           /* pC = src + plane + row + 8    */
    add     %r11, %r12
    add     %r10, %r12
    add     $8,   %r12

    mov     %r12, %r14             /* pJm = pC - row                */
    sub     %r10, %r14
    lea     (%r12,%r10), %r15      /* pJp = pC + row                */
    mov     %r12, %r8              /* pIm = pC - plane              */
    sub     %r11, %r8
    lea     (%r12,%r11), %r9       /* pIp = pC + plane              */

    mov     8(%rsp), %r13          /* pD = dst + plane + row + 8    */
    add     %r11, %r13
    add     %r10, %r13
    add     $8,   %r13

    mov     %rsi, %rbx             /* iCnt = N                      */
.Li:
    mov     %rsi, %rdx             /* jCnt = N                      */
.Lj:
    mov     %rsi, %rcx
    shr     $2, %rcx               /* kVecCnt = N / 4               */
    mov     %rsi, %rax
    and     $3, %rax               /* kScaCnt = N % 4               */

    test    %rcx, %rcx
    jz      .Lk_sca

    .p2align 4
.Lk_vec:
    vmovupd (%r12), %ymm0                   /* c                */
    vaddpd  %ymm0, %ymm0, %ymm4             /* 2c               */
    vmovupd -8(%r12), %ymm1
    vaddpd  8(%r12), %ymm1, %ymm1           /* kn               */
    vsubpd  %ymm4, %ymm1, %ymm1             /* kn - 2c          */
    vmovupd (%r14), %ymm2
    vaddpd  (%r15), %ymm2, %ymm2            /* jn               */
    vsubpd  %ymm4, %ymm2, %ymm2             /* jn - 2c          */
    vmovupd (%r8), %ymm3
    vaddpd  (%r9), %ymm3, %ymm3             /* in               */
    vsubpd  %ymm4, %ymm3, %ymm3             /* in - 2c          */
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2             /* d1+d2+d3         */
    vmulpd  %ymm7, %ymm2, %ymm2             /* 0.125 * ...      */
    vaddpd  %ymm2, %ymm0, %ymm0             /* + c              */
    vmovupd %ymm0, (%r13)

    add     $32, %r12
    add     $32, %r13
    add     $32, %r14
    add     $32, %r15
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lk_vec

    test    %rax, %rax
    jz      .Lj_next

    .p2align 4
.Lk_sca:
    vmovsd  (%r12), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm4
    vmovsd  -8(%r12), %xmm1
    vaddsd  8(%r12), %xmm1, %xmm1
    vsubsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%r14), %xmm2
    vaddsd  (%r15), %xmm2, %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%r8), %xmm3
    vaddsd  (%r9), %xmm3, %xmm3
    vsubsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)

    add     $8, %r12
    add     $8, %r13
    add     $8, %r14
    add     $8, %r15
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Lk_sca

.Lj_next:
    /* pointers advanced n-2 elements; step on to (i, j+1, 1) = + 16 */
    add     $16, %r12
    add     $16, %r13
    add     $16, %r14
    add     $16, %r15
    add     $16, %r8
    add     $16, %r9
    dec     %rdx
    jnz     .Lj

    /* step on to (i+1, 1, 1) : + 2*row */
    lea     (%r10,%r10), %rax
    add     %rax, %r12
    add     %rax, %r13
    add     %rax, %r14
    add     %rax, %r15
    add     %rax, %r8
    add     %rax, %r9
    dec     %rbx
    jnz     .Li

    /* swap source and destination for the next sweep */
    mov     (%rsp), %rax
    mov     8(%rsp), %rcx
    mov     %rcx, (%rsp)
    mov     %rax, 8(%rsp)
    dec     %rdi
    jnz     .Lsweep

.Ldone:
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.LC0:
    .double 0.125, 0.125, 0.125, 0.125

    .section .note.GNU-stack,"",@progbits
