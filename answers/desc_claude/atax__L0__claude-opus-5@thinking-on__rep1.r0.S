/* atax: y = A^T * (A * x)   (call-id: 545526) */
/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)                           */
/* rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp        */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12

        testq   %rdi, %rdi
        jle     .Lret
        testq   %rsi, %rsi
        jle     .Lret

/* ---------------- y[0..n-1] = 0 ---------------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
        movq    %rsi, %r12
        andq    $-4, %r12
.Lzero4:
        cmpq    %r12, %rax
        jge     .Lzero1
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lzero4
.Lzero1:
        cmpq    %rsi, %rax
        jge     .Lzerodone
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lzero1
.Lzerodone:

/* ---------------- setup ---------------- */
        movq    %rdx, %rbx              /* row pointer into A      */
        leaq    0(,%rsi,8), %r10        /* row stride in bytes     */
        xorq    %r11, %r11              /* i = 0                   */

/* ================ outer loop over rows ================ */
.Liloop:
/* -------- tmp[i] = dot(A[i,:], x) -------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        xorq    %rax, %rax
        movq    %rsi, %r12
        andq    $-8, %r12
.Ldot8:
        cmpq    %r12, %rax
        jge     .Ldot4setup
        vmovupd (%rbx,%rax,8), %ymm2
        vmovupd 32(%rbx,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        jmp     .Ldot8
.Ldot4setup:
        vaddpd  %ymm1, %ymm0, %ymm0
        movq    %rsi, %r12
        andq    $-4, %r12
.Ldot4:
        cmpq    %r12, %rax
        jge     .Ldothsum
        vmovupd (%rbx,%rax,8), %ymm2
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax
        jmp     .Ldot4
.Ldothsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = scalar partial sum */
.Ldot1:
        cmpq    %rsi, %rax
        jge     .Ldotstore
        vmovsd  (%rbx,%rax,8), %xmm2
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rax
        jmp     .Ldot1
.Ldotstore:
        vmovsd  %xmm0, (%r9,%r11,8)             /* tmp[i] = dot        */
        vbroadcastsd (%r9,%r11,8), %ymm4        /* ymm4 = {dot,...}    */

/* -------- y[0..n-1] += A[i,:] * tmp[i] -------- */
        xorq    %rax, %rax
        movq    %rsi, %r12
        andq    $-8, %r12
.Lax8:
        cmpq    %r12, %rax
        jge     .Lax4setup
        vmovupd (%rbx,%rax,8), %ymm2
        vmovupd 32(%rbx,%rax,8), %ymm3
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  (%r8,%rax,8), %ymm2, %ymm2
        vaddpd  32(%r8,%rax,8), %ymm3, %ymm3
        vmovupd %ymm2, (%r8,%rax,8)
        vmovupd %ymm3, 32(%r8,%rax,8)
        addq    $8, %rax
        jmp     .Lax8
.Lax4setup:
        movq    %rsi, %r12
        andq    $-4, %r12
.Lax4:
        cmpq    %r12, %rax
        jge     .Lax1
        vmovupd (%rbx,%rax,8), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  (%r8,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lax4
.Lax1:
        cmpq    %rsi, %rax
        jge     .Linext
        vmovsd  (%rbx,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r8,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rax,8)
        incq    %rax
        jmp     .Lax1

.Linext:
        addq    %r10, %rbx              /* next row of A */
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Liloop

.Lret:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
