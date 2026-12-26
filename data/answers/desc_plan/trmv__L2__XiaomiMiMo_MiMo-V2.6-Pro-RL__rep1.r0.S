        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        /* System V: rdi = n, rsi = L, rdx = x, rcx = y */
        movq    %rdi, %r11              /* rows remaining = n          */
        movq    %rdi, %r10
        salq    $3, %r10                /* byte stride between rows = 8n */
        movq    $1, %rdi                /* len = i+1, starts at 1      */

        testq   %r11, %r11              /* n >= 1 is guaranteed, but   */
        jz      .Lret                   /* keep the guard harmless     */

        .p2align 4
.Lrow:
        /* per row i: dot product of L[i,0..i] with x[0..i] */
        movq    %rdi, %r8               /* elements left in this row   */
        movq    %rsi, %rax              /* walking pointer over L row  */
        movq    %rdx, %r9               /* walking pointer over x      */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail accumulator     */

        /* ---- 16-elements-at-a-time block loop (4 accumulators) ---- */
        cmpq    $16, %r8
        jb      .Lvec4
        .p2align 4
.Lbig:
        vmovupd (%rax), %ymm4
        vmovupd (%r9),  %ymm5
        vmovupd 32(%rax), %ymm6
        vmovupd 32(%r9),  %ymm7
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        vmovupd 64(%rax), %ymm4
        vmovupd 64(%r9),  %ymm5
        vmovupd 96(%rax), %ymm6
        vmovupd 96(%r9),  %ymm7
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $128, %rax
        addq    $128, %r9
        subq    $16, %r8
        cmpq    $16, %r8
        jae     .Lbig

        /* ---- 4-elements-at-a-time loop ---- */
.Lvec4:
        cmpq    $4, %r8
        jb      .Ltail
        .p2align 4
.Lv4:
        vmovupd (%rax), %ymm4
        vmovupd (%r9),  %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %r9
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lv4

        /* ---- scalar tail: 0..3 leftover elements, stops exactly at j = i ---- */
.Ltail:
        testq   %r8, %r8
        jz      .Lred
.Ltailloop:
        vmovsd  (%rax), %xmm9
        vmulsd  (%r9),  %xmm9, %xmm9
        vaddsd  %xmm9,  %xmm8, %xmm8
        addq    $8, %rax
        addq    $8, %r9
        decq    %r8
        jnz     .Ltailloop

        /* ---- horizontal reduction and single store of y[i] ---- */
.Lred:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm6
        vaddpd  %xmm6, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = sum of both lanes */
        vaddsd  %xmm8, %xmm0, %xmm0     /* add the scalar tail         */
        vmovsd  %xmm0, (%rcx)

        /* next row: L += 8n, y += 8, len += 1, rows -= 1 */
        addq    %r10, %rsi
        addq    $8, %rcx
        incq    %rdi
        decq    %r11
        jnz     .Lrow

.Lret:
        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
