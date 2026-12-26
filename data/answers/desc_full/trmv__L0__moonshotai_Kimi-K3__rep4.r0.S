/* void trmv(long n, const double *L, const double *x, double *y)
 *
 *   rdi = n, rsi = L, rdx = x, rcx = y   (System V AMD64 ABI)
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 * Upper-triangular entries of L are never touched.
 */
    .text
    .align  16
    .globl  trmv
    .type   trmv, @function

trmv:
    pushq   %rbx

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10
    shlq    $3, %r10                /* r10 = row stride in bytes = 8*n  */
    xorq    %r8, %r8                /* r8  = i                          */
    movq    %rsi, %r9               /* r9  = &L[i*n] (row pointer)      */

.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0     /* 4-wide accumulator = 0           */
    xorq    %r11, %r11              /* j = 0                            */

    leaq    1(%r8), %rbx
    shrq    $2, %rbx                /* rbx = (i+1)/4 full 4-blocks      */
    jz      .Ltail_test

.Lvec_loop:
    vmovupd (%r9,%r11,8), %ymm1     /* L[i*n + j .. j+3]                */
    vmulpd  (%rdx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    decq    %rbx
    jnz     .Lvec_loop

    /* horizontal sum of ymm0 -> xmm0[63:0] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail_test:
    cmpq    %r11, %r8               /* any remainder j <= i left?       */
    jl      .Lstore

.Ltail_loop:
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    cmpq    %r11, %r8
    jge     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = dot product               */
    addq    %r10, %r9               /* advance to next row of L         */
    incq    %r8                     /* i++                              */
    cmpq    %r8, %rdi
    jg      .Louter                 /* while (i < n)                    */

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
