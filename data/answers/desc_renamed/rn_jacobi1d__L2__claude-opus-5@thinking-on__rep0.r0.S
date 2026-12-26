/* call-id: 766710 */
/* void avg3_sweeps(double *w, long reps, double *u, long len)
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Each round:
 *   w[i] = (u[i-1]+u[i]+u[i+1])/3   for 1 <= i <= len-2
 *   u[i] = (w[i-1]+w[i]+w[i+1])/3   for 1 <= i <= len-2
 *
 * Each sweep reads only the *other* array, so it is a pure stencil pass
 * and can be vectorized directly.  True division by 3.0 is used (not a
 * reciprocal multiply) so results are bit-identical to the C version.
 */

        .section .rodata
        .align 8
.LC3:   .double 3.0

        .text

/* ------------------------------------------------------------------ */
/* One sweep:  dst[1+j] = (src[j] + src[1+j] + src[2+j]) / 3          */
/*             for j = 0 .. r8-1   (r8 = len-2, unchanged)            */
/* clobbers: rax, r11, rbx, ymm0-ymm2, ymm4-ymm6                      */
/* ymm15 holds 3.0 broadcast                                          */
/* ------------------------------------------------------------------ */
.macro  SWEEP s, d
        mov     \s, %r11                /* read cursor  = src + j     */
        lea     8(\d), %rax             /* write cursor = dst + 1 + j */
        mov     %r8, %rbx               /* remaining element count    */

        sub     $8, %rbx
        jb      2f
1:      /* 8 doubles per iteration */
        vmovupd   (%r11), %ymm0
        vmovupd  8(%r11), %ymm1
        vmovupd 16(%r11), %ymm2
        vmovupd 32(%r11), %ymm4
        vmovupd 40(%r11), %ymm5
        vmovupd 48(%r11), %ymm6
        vaddpd  %ymm1,  %ymm0, %ymm0
        vaddpd  %ymm5,  %ymm4, %ymm4
        vaddpd  %ymm2,  %ymm0, %ymm0
        vaddpd  %ymm6,  %ymm4, %ymm4
        vdivpd  %ymm15, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm4, %ymm4
        vmovupd %ymm0,   (%rax)
        vmovupd %ymm4, 32(%rax)
        add     $64, %r11
        add     $64, %rax
        sub     $8, %rbx
        jae     1b
2:      add     $8, %rbx                /* 0 .. 7 left */

        cmp     $4, %rbx
        jb      3f
        vmovupd   (%r11), %ymm0
        vmovupd  8(%r11), %ymm1
        vmovupd 16(%r11), %ymm2
        vaddpd  %ymm1,  %ymm0, %ymm0
        vaddpd  %ymm2,  %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        add     $32, %r11
        add     $32, %rax
        sub     $4, %rbx
3:
        test    %rbx, %rbx
        jz      5f
4:      /* scalar tail */
        vmovsd    (%r11), %xmm0
        vaddsd   8(%r11), %xmm0, %xmm0
        vaddsd  16(%r11), %xmm0, %xmm0
        vdivsd  %xmm15,   %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %r11
        add     $8, %rax
        dec     %rbx
        jnz     4b
5:
.endm

/* ------------------------------------------------------------------ */
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
        .align  16
avg3_sweeps:
        push    %rbx

        cmp     $3, %rcx                /* need len >= 3 */
        jl      .Ldone
        test    %rsi, %rsi              /* need reps >= 1 */
        jle     .Ldone

        mov     %rcx, %r8
        sub     $2, %r8                 /* n = len - 2 interior points */

        vbroadcastsd .LC3(%rip), %ymm15

        .align  16
.Louter:
        SWEEP   %rdx, %rdi              /* u -> w */
        SWEEP   %rdi, %rdx              /* w -> u */
        dec     %rsi
        jnz     .Louter

.Ldone:
        vzeroupper
        pop     %rbx
        ret
        .size   avg3_sweeps, .-avg3_sweeps
        .section .note.GNU-stack,"",@progbits
