        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        /* SysV AMD64: rdi = n, rsi = L, rdx = x, rcx = y  (void return) */

        testq   %rdi, %rdi
        jz      .Ldone                      /* n >= 1 per spec; defensive */

        movq    %rdi, %rax                  /* rax = rows remaining          */
        leaq    0(,%rdi,8), %r8             /* r8  = 8*n = row stride of L   */
        movq    $8, %r9                     /* r9  = 8*(i+1): row length     */

        /* %rsi = &L[i][0], %rdx = x, %rcx = &y[i] */
.Lrow:
        movq    %rsi, %r10                  /* L read pointer (row start)    */
        movq    %rdx, %r11                  /* x read pointer (column 0)     */
        movq    %r9, %rdi                   /* bytes left in this row        */

        vxorpd  %ymm0, %ymm0, %ymm0         /* 4 vector accumulators         */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm6, %ymm6, %ymm6         /* 128-bit tail accumulator      */

        /* ---- stage A: 16 elements (128 bytes) per iteration ---- */
.La:
        cmpq    $128, %rdi
        jb      .Lb
        vmovupd (%r10),      %ymm4
        vmovupd (%r11),      %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%r10),    %ymm4
        vmovupd 32(%r11),    %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%r10),    %ymm4
        vmovupd 64(%r11),    %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(%r10),    %ymm4
        vmovupd 96(%r11),    %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $128, %r10
        addq    $128, %r11
        subq    $128, %rdi
        jmp     .La

        /* ---- stage B: 4 elements (32 bytes) per iteration ---- */
.Lb:
        cmpq    $32, %rdi
        jb      .Lc
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $32, %rdi
        jmp     .Lb

        /* ---- stage C: at most one 2-element tail (16 bytes) ---- */
.Lc:
        cmpq    $16, %rdi
        jb      .Ld
        vmovupd (%r10), %xmm4
        vmovupd (%r11), %xmm5
        vmulpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm6, %xmm6
        addq    $16, %r10
        addq    $16, %r11
        subq    $16, %rdi

        /* ---- stage D: at most one scalar tail (8 bytes) ---- */
.Ld:
        cmpq    $8, %rdi
        jb      .Lreduce
        vmovsd  (%r10), %xmm4
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6

        /* ---- reduction: ymm0..ymm3 + tail -> lane 0 of xmm0 ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0         /* (0+2),(1+3)                  */
        vaddpd  %xmm6, %xmm0, %xmm0         /* tail into lanes 0 and 1      */
        vmovhlps %xmm0, %xmm0, %xmm4        /* xmm4 lane 0 = xmm0 lane 1    */
        vaddsd  %xmm4, %xmm0, %xmm0

        /* ---- store y[i] and advance to the next row ---- */
        vmovsd  %xmm0, (%rcx)
        addq    %r8, %rsi                   /* next row of L                */
        addq    $8, %r9                     /* next row is 8 bytes longer   */
        addq    $8, %rcx                    /* next output element          */
        subq    $1, %rax
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
