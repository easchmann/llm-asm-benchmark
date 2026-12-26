        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        endbr64
        /* 7th argument (const double *r) is on the stack: 8(%rsp) */
        movq    8(%rsp), %r11

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* m  */
        movq    %rsi, %r12              /* n  */
        movq    %rcx, %r13              /* s  */
        movq    %r8,  %r14              /* q  */
        movq    %r9,  %r15              /* p  */
                                        /* %rdx = A, %r11 = r */

        /* ================= s[i] = 0.0 for i in [0,m) ================= */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r13, %rdi              /* write pointer into s */
        movq    %rbx, %rcx              /* remaining elements   */
1:      cmpq    $4, %rcx
        jb      2f
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     1b
2:      testq   %rcx, %rcx
        jz      3f
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     2b
3:

        /* ================= main row loop  i = 0 .. n-1 ================= */
        xorq    %rax, %rax              /* i = 0 */
4:      cmpq    %r12, %rax
        jge     7f

        vbroadcastsd (%r11, %rax, 8), %ymm5   /* vri = r[i] (4 lanes) */
        vxorpd  %ymm4, %ymm4, %ymm4           /* q accumulator 0 */
        vxorpd  %ymm8, %ymm8, %ymm8           /* q accumulator 1 */
        vxorpd  %xmm10, %xmm10, %xmm10        /* q accumulator (tail) */

        movq    %rdx, %rdi              /* A row pointer   */
        movq    %r13, %rsi              /* s write pointer */
        movq    %r15, %r10              /* p read pointer  */
        movq    %rbx, %rcx              /* j count = m     */

        /* ---------- 8 elements per iteration (two ymm blocks) ---------- */
5:      cmpq    $8, %rcx
        jb      8f
        vmovupd (%rdi), %ymm0           /* a0 = A[i,j..j+3] */
        vmovupd 32(%rdi), %ymm1         /* a1 */
        vmovupd (%rsi), %ymm2           /* s0 */
        vmovupd 32(%rsi), %ymm3         /* s1 */
        vmulpd  %ymm5, %ymm0, %ymm6     /* r*a0 */
        vmulpd  %ymm5, %ymm1, %ymm7     /* r*a1 */
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd %ymm2, (%rsi)           /* s0 += r*a0 */
        vmovupd %ymm3, 32(%rsi)         /* s1 += r*a1 */
        vmovupd (%r10), %ymm2           /* p0 */
        vmovupd 32(%r10), %ymm3         /* p1 */
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm4, %ymm4     /* qacc0 += a0*p0 */
        vaddpd  %ymm3, %ymm8, %ymm8     /* qacc1 += a1*p1 */
        addq    $64, %rdi
        addq    $64, %rsi
        addq    $64, %r10
        subq    $8, %rcx
        jmp     5b

        /* ---------- 4 elements per iteration ---------- */
8:      cmpq    $4, %rcx
        jb      6f
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm5, %ymm0, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        vmovupd (%r10), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        addq    $32, %rdi
        addq    $32, %rsi
        addq    $32, %r10
        subq    $4, %rcx
        jmp     8b

        /* ---------- scalar tail (0..3 elements) ---------- */
6:      testq   %rcx, %rcx
        jz      9f
        vmovsd  (%rdi), %xmm0           /* a    = A[i*m+j] */
        vmovsd  (%rsi), %xmm2           /* s[j] */
        vmulsd  %xmm5, %xmm0, %xmm6     /* r[i]*a */
        vaddsd  %xmm6, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)           /* s[j] += r[i]*a */
        vmovsd  (%r10), %xmm3           /* p[j] */
        vmulsd  %xmm0, %xmm3, %xmm3     /* a*p[j] */
        vaddsd  %xmm3, %xmm10, %xmm10
        addq    $8, %rdi
        addq    $8, %rsi
        addq    $8, %r10
        decq    %rcx
        jmp     6b

        /* ---------- horizontal sum -> q[i] ---------- */
9:      vaddpd  %ymm8, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm0
        vaddpd  %xmm4, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = full vector sum */
        vaddsd  %xmm10, %xmm0, %xmm0    /* plus tail sum */
        vmovsd  %xmm0, (%r14, %rax, 8)  /* q[i] = ... */

        addq    $1, %rax
        leaq    (%rdx, %rbx, 8), %rdx   /* row pointer += m */
        jmp     4b

7:      vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
