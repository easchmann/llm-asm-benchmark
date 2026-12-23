        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        testq   %rdi, %rdi
        jz      .Ldone
        movq    %rdi, %rax              /* rows remaining = n            */
        leaq    0(,%rdi,8), %r8         /* row stride of L in bytes = 8n */
        movq    $1, %rdi                /* elements left in row = i+1    */

        /* ---- outer loop over rows (do-while, n >= 1) ---- */
.Lrow:
        movq    %rsi, %r10              /* L read pointer (row start)    */
        movq    %rdx, %r11              /* x read pointer (column 0)     */
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 vector accumulators         */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm6, %ymm6, %ymm6     /* 128-bit tail accumulator      */

        /* ---- stage A: 16 elements per iteration ---- */
.La:
        cmpq    $16, %rdi
        jb      .Lb
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%r10), %ymm4
        vmovupd 64(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(%r10), %ymm4
        vmovupd 96(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $128, %r10
        addq    $128, %r11
        subq    $16, %rdi
        jmp     .La

        /* ---- stage B: 4 elements per iteration ---- */
.Lb:
        cmpq    $4, %rdi
        jb      .Lc
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm5, %ymm5, %ymm5     /* dummy-free: keep pipelining   */
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rdi
        jmp     .Lb

        /* ---- stage C: at most one 2-element tail ---- */
.Lc:
        cmpq    $2, %rdi
        jb      .Ld
        vmovupd (%r10), %xmm4
        vmovupd (%r11), %xmm5
        vmulpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm6, %xmm6      /* accumulate into xmm6 (safe)  */
        addq    $16, %r10
        addq    $16, %r11
        subq    $2, %rdi

        /* ---- stage D: at most one scalar tail ---- */
.Ld:
        cmpq    $1, %rdi
        jb      .Lreduce
        vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6

        /* ---- reduction: ymm0..ymm3 + tail -> lane 0 of xmm0 ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0      /* (0+2),(1+3)                  */
        vaddpd  %xmm6, %xmm0, %xmm0      /* tail lanes 0 and 1           */
        vmovhlps %xmm0, %xmm0, %xmm4     /* xmm4 lane 0 = xmm0 lane 1    */
        vaddsd  %xmm4, %xmm0, %xmm0

        /* ---- store y[i] and advance ---- */
        vmovsd  %xmm0, (%rcx)
        addq    %r8, %rsi                /* next row of L                */
        addq    $8, %rcx                 /* next output element          */
        addq    $1, %rdi                 /* next row is 1 element longer */
        subq    $1, %rax
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
