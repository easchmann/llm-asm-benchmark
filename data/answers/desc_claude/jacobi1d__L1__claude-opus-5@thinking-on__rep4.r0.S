/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *     for i in 1..n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i in 1..n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * call-id: 990815
 */

        .section .rodata
        .align 8
.Lthree:
        .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* One sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3 for i = 1 .. n-2
 * uses: rax (index j = i-1, 0 .. m-1), r10 (scratch), r11 = m = n-2
 *       ymm3 = { 3.0, 3.0, 3.0, 3.0 }
 * clobbers ymm0,ymm1,ymm2,ymm4,ymm5,ymm6
 */
.macro PASS src, dst
        xorl    %eax, %eax              /* j = 0 */
        movq    %r11, %r10
        subq    $8, %r10                /* m - 8 */
        js      20f                     /* m < 8 -> skip 8-wide loop */
10:
        vmovupd (\src,%rax,8), %ymm0    /* src[j+0 .. j+3]   (= A[i-1]) */
        vmovupd 8(\src,%rax,8), %ymm1   /* src[j+1 .. j+4]   (= A[i])   */
        vmovupd 16(\src,%rax,8), %ymm2  /* src[j+2 .. j+5]   (= A[i+1]) */
        vmovupd 32(\src,%rax,8), %ymm4
        vmovupd 40(\src,%rax,8), %ymm5
        vmovupd 48(\src,%rax,8), %ymm6
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm4, %ymm4
        vdivpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm0, 8(\dst,%rax,8)   /* dst[j+1 .. j+4] */
        vmovupd %ymm4, 40(\dst,%rax,8)  /* dst[j+5 .. j+8] */
        addq    $8, %rax
        cmpq    %r10, %rax
        jle     10b
20:
        /* at most one 4-wide block remains */
        movq    %r11, %r10
        subq    $4, %r10                /* m - 4 */
        cmpq    %r10, %rax
        jg      30f
        vmovupd (\src,%rax,8), %ymm0
        vmovupd 8(\src,%rax,8), %ymm1
        vmovupd 16(\src,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%rax,8)
        addq    $4, %rax
30:
        cmpq    %r11, %rax
        jge     40f
35:
        vmovsd  (\src,%rax,8), %xmm0
        vaddsd  8(\src,%rax,8), %xmm0, %xmm0
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%rax,8)
        addq    $1, %rax
        cmpq    %r11, %rax
        jl      35b
40:
.endm

jacobi1d:
        testq   %rdi, %rdi
        jle     .Ldone                  /* tsteps <= 0 : nothing to do */

        leaq    -2(%rsi), %r11          /* m = n - 2  (>= 1) */
        testq   %r11, %r11
        jle     .Ldone

        vbroadcastsd .Lthree(%rip), %ymm3

.Ltloop:
        PASS    %rdx, %rcx              /* A -> B */
        PASS    %rcx, %rdx              /* B -> A */
        decq    %rdi
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d
        .section .note.GNU-stack,"",@progbits
