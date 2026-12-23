/* call-id: 971001
 *
 * void avg3_sweeps(double *w, long reps, double *u, long len)
 *
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Repeat reps times:
 *     for i in 1..len-2:  w[i] = (u[i-1] + u[i] + u[i+1]) / 3
 *     for i in 1..len-2:  u[i] = (w[i-1] + w[i] + w[i+1]) / 3
 *
 * Elements 0 and len-1 of both arrays are untouched.
 */

        .section .rodata
        .p2align 3
.LC3:   .double 3.0

        .text
        .p2align 4
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function

/* ------------------------------------------------------------------ *
 * One sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3, i = 1 .. len-2
 *
 * clobbers: rax, r11, ymm0-ymm2, ymm5-ymm7
 * needs:    rcx = len, ymm3 = {3.0,...}, xmm4 = 3.0
 * src and dst do not overlap, so stores never disturb pending loads.
 * ------------------------------------------------------------------ */
.macro  SWEEP src, dst, tag

        movl    $1, %eax                /* i = 1 */

        /* ---- 8 elements per iteration: need i <= len-9 ---- */
        leaq    -8(%rcx), %r11          /* i < len-8  <=>  i <= len-9 */
        cmpq    %r11, %rax
        jge     .Lv4chk_\tag
        .p2align 4
.Lv8_\tag:
        vmovupd -8(\src,%rax,8), %ymm0
        vmovupd (\src,%rax,8), %ymm1
        vmovupd 8(\src,%rax,8), %ymm2
        vmovupd 24(\src,%rax,8), %ymm5
        vmovupd 32(\src,%rax,8), %ymm6
        vmovupd 40(\src,%rax,8), %ymm7
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm5, %ymm5
        vdivpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm5, %ymm5
        vmovupd %ymm0, (\dst,%rax,8)
        vmovupd %ymm5, 32(\dst,%rax,8)
        addq    $8, %rax
        cmpq    %r11, %rax
        jl      .Lv8_\tag

.Lv4chk_\tag:
        /* ---- 4 elements per iteration: need i <= len-5 ---- */
        leaq    -4(%rcx), %r11          /* i < len-4  <=>  i <= len-5 */
        jmp     .Lv4cond_\tag
        .p2align 4
.Lv4_\tag:
        vmovupd -8(\src,%rax,8), %ymm0
        vmovupd (\src,%rax,8), %ymm1
        vmovupd 8(\src,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (\dst,%rax,8)
        addq    $4, %rax
.Lv4cond_\tag:
        cmpq    %r11, %rax
        jl      .Lv4_\tag

        /* ---- scalar tail: i <= len-2 ---- */
        leaq    -1(%rcx), %r11          /* i < len-1 */
        jmp     .Lscond_\tag
        .p2align 4
.Ls_\tag:
        vmovsd  -8(\src,%rax,8), %xmm0
        vaddsd  (\src,%rax,8), %xmm0, %xmm0
        vaddsd  8(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst,%rax,8)
        addq    $1, %rax
.Lscond_\tag:
        cmpq    %r11, %rax
        jl      .Ls_\tag
.endm

avg3_sweeps:
        testq   %rsi, %rsi
        jle     .Lret                   /* reps <= 0 : nothing to do   */
        cmpq    $3, %rcx
        jl      .Lret                   /* len < 3   : no interior     */

        vbroadcastsd .LC3(%rip), %ymm3  /* {3.0, 3.0, 3.0, 3.0} */
        vmovsd  .LC3(%rip), %xmm4       /* 3.0                  */

        .p2align 4
.Lrep:
        SWEEP   %rdx, %rdi, uw          /* w[] <- avg3(u[]) */
        SWEEP   %rdi, %rdx, wu          /* u[] <- avg3(w[]) */
        decq    %rsi
        jne     .Lrep

        vzeroupper
.Lret:
        ret

        .size   avg3_sweeps, .-avg3_sweeps
        .section .note.GNU-stack,"",@progbits
