/* avg3_sweeps: reps rounds of three-point averaging
 *   void avg3_sweeps(double *w, long reps, double *u, long len)
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Each round:
 *   w[i] = (u[i-1] + u[i] + u[i+1]) / 3   for 1 <= i <= len-2
 *   u[i] = (w[i-1] + w[i] + w[i+1]) / 3   for 1 <= i <= len-2
 *
 * Summation grouping is ((a+b)+c) and the scaling is a true division by
 * 3.0, so results are bit-identical to the straightforward scalar code.
 */

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text

/* One sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3, i = 1 .. len-2
 *
 * uses:  rcx = element counter (0 .. n-1, element index = rcx+1)
 *        r8  = scratch limit
 *        r9  = n            (= len-2)
 *        r10 = n & -8
 *        r12 = n & -4
 *        ymm3 = { 3.0, 3.0, 3.0, 3.0 }
 */
.macro SWEEP src, dst
    xorl        %ecx, %ecx
    movq        %r10, %r8                   /* 8-wide limit */
    testq       %r8, %r8
    jz          2f
1:
    vmovupd       (\src,%rcx,8), %ymm0      /* src[i-1 .. i+2] */
    vmovupd      8(\src,%rcx,8), %ymm1      /* src[i   .. i+3] */
    vmovupd     16(\src,%rcx,8), %ymm2      /* src[i+1 .. i+4] */
    vmovupd     32(\src,%rcx,8), %ymm4
    vmovupd     40(\src,%rcx,8), %ymm5
    vmovupd     48(\src,%rcx,8), %ymm6
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm5, %ymm4, %ymm4
    vaddpd      %ymm2, %ymm0, %ymm0
    vaddpd      %ymm6, %ymm4, %ymm4
    vdivpd      %ymm3, %ymm0, %ymm0
    vdivpd      %ymm3, %ymm4, %ymm4
    vmovupd     %ymm0,  8(\dst,%rcx,8)
    vmovupd     %ymm4, 40(\dst,%rcx,8)
    addq        $8, %rcx
    cmpq        %r8, %rcx
    jb          1b
2:
    movq        %r12, %r8                   /* 4-wide limit */
    cmpq        %r8, %rcx
    jae         4f
3:
    vmovupd       (\src,%rcx,8), %ymm0
    vmovupd      8(\src,%rcx,8), %ymm1
    vmovupd     16(\src,%rcx,8), %ymm2
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vdivpd      %ymm3, %ymm0, %ymm0
    vmovupd     %ymm0, 8(\dst,%rcx,8)
    addq        $4, %rcx
    cmpq        %r8, %rcx
    jb          3b
4:
    cmpq        %r9, %rcx
    jae         6f
5:
    vmovsd        (\src,%rcx,8), %xmm0
    vaddsd       8(\src,%rcx,8), %xmm0, %xmm0
    vaddsd      16(\src,%rcx,8), %xmm0, %xmm0
    vdivsd      %xmm3, %xmm0, %xmm0
    vmovsd      %xmm0, 8(\dst,%rcx,8)
    addq        $1, %rcx
    cmpq        %r9, %rcx
    jb          5b
6:
.endm

    .globl      avg3_sweeps
    .type       avg3_sweeps, @function
avg3_sweeps:
    pushq       %rbx
    pushq       %r12

    movq        %rdi, %r11                  /* w */
    movq        %rdx, %rbx                  /* u */

    movq        %rcx, %r9
    subq        $2, %r9                     /* n = len - 2 */
    jle         .Ldone                      /* nothing interior to write */

    movq        %r9, %r10
    andq        $-8, %r10                   /* n & -8 */
    movq        %r9, %r12
    andq        $-4, %r12                   /* n & -4 */

    vbroadcastsd .Lthree(%rip), %ymm3

.Lrep:
    SWEEP       %rbx, %r11                  /* w <- avg3(u) */
    SWEEP       %r11, %rbx                  /* u <- avg3(w) */
    decq        %rsi
    jnz         .Lrep

.Ldone:
    vzeroupper
    popq        %r12
    popq        %rbx
    ret
    .size       avg3_sweeps, .-avg3_sweeps

    .section .note.GNU-stack,"",@progbits
