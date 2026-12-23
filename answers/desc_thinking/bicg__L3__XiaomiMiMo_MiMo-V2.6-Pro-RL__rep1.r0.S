        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        /*
         *  rdi = m      rsi = n     rdx = A
         *  rcx = s      r8  = q     r9  = p
         *  r (7th arg)  = 32(%rsp)  after the three pushes
         */
        movq    32(%rsp), %r11              /* r */

        /* ---------- zero s[0 .. m-1] ---------- */
        movq    %rcx, %r10                  /* cursor over s          */
        movq    %rdi, %rbx                  /* remaining elements     */
        vpxor   %ymm0, %ymm0, %ymm0         /* +0.0                   */
        cmpq    $8, %rbx
        jb      .Lz_t4
        .p2align 4
.Lz_8:
        vmovupd %ymm0, 0(%r10)
        vmovupd %ymm0, 32(%r10)
        addq    $64, %r10
        subq    $8, %rbx
        cmpq    $8, %rbx
        jae     .Lz_8
.Lz_t4:
        cmpq    $4, %rbx
        jb      .Lz_t1
        vmovupd %ymm0, 0(%r10)
        addq    $32, %r10
        subq    $4, %rbx
.Lz_t1:
        testq   %rbx, %rbx
        jz      .Lrows
.Lz_1:
        vmovsd  %xmm0, 0(%r10)
        addq    $8, %r10
        decq    %rbx
        jnz     .Lz_1

        /* ---------- loop over the n rows ---------- */
.Lrows:
        testq   %rsi, %rsi
        jz      .Ldone
        .p2align 4
.Lrow:
        vbroadcastsd 0(%r11), %ymm4        /* ymm4 = r[i]            */
        movq    %rcx, %r12                  /* cursor over s          */
        movq    %r9,  %r13                  /* cursor over p          */
        movq    %rdi, %rbx                  /* counter = m            */
        vpxor   %ymm0, %ymm0, %ymm0         /* q accumulator 0        */
        vpxor   %ymm1, %ymm1, %ymm1         /* q accumulator 1        */
        vpxor   %ymm7, %ymm7, %ymm7         /* scalar tail accumulator*/
        cmpq    $8, %rbx
        jb      .Lcol4
        .p2align 4
.Lcol8:
        vmovupd 0(%rdx),  %ymm2             /* A[i][j .. j+3]         */
        vmovupd 32(%rdx), %ymm3             /* A[i][j+4 .. j+7]       */
        vmovupd 0(%r13),  %ymm5             /* p[j .. j+3]            */
        vmovupd 32(%r13), %ymm6             /* p[j+4 .. j+7]          */
        vmulpd  %ymm5, %ymm2, %ymm5         /* A * p                  */
        vmulpd  %ymm6, %ymm3, %ymm6
        vaddpd  %ymm5, %ymm0, %ymm0         /* qaccum += A * p        */
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm4, %ymm2, %ymm2         /* r[i] * A               */
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  0(%r12),  %ymm2, %ymm2      /* s += r[i] * A          */
        vaddpd  32(%r12), %ymm3, %ymm3
        vmovupd %ymm2, 0(%r12)
        vmovupd %ymm3, 32(%r12)
        addq    $64, %rdx
        addq    $64, %r12
        addq    $64, %r13
        subq    $8, %rbx
        cmpq    $8, %rbx
        jae     .Lcol8
.Lcol4:
        cmpq    $4, %rbx
        jb      .Lcol1
        vmovupd 0(%rdx), %ymm2
        vmovupd 0(%r13), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  0(%r12), %ymm2, %ymm2
        vmovupd %ymm2, 0(%r12)
        addq    $32, %rdx
        addq    $32, %r12
        addq    $32, %r13
        subq    $4, %rbx
.Lcol1:
        testq   %rbx, %rbx
        jz      .Lsum
.Lcol1_loop:
        vmovsd  0(%rdx), %xmm2
        vmovsd  0(%r13), %xmm5
        vmulsd  %xmm5, %xmm2, %xmm5         /* A * p                  */
        vaddsd  %xmm5, %xmm7, %xmm7         /* scalar q accumulator   */
        vmulsd  %xmm4, %xmm2, %xmm2         /* r[i] * A               */
        vaddsd  0(%r12), %xmm2, %xmm2       /* s += r[i] * A          */
        vmovsd  %xmm2, 0(%r12)
        addq    $8, %rdx
        addq    $8, %r12
        addq    $8, %r13
        decq    %rbx
        jnz     .Lcol1_loop

        /* ---------- horizontal reduction, store q[i] ---------- */
.Lsum:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0         /* add scalar tail sum    */
        vmovsd  %xmm0, 0(%r8)
        addq    $8, %r8                     /* q++                    */
        addq    $8, %r11                    /* r++                    */
        decq    %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
