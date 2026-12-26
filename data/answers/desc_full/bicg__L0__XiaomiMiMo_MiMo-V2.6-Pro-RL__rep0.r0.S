        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        /*
         * void bicg(long m, long n, const double *A,
         *           double *s, double *q, const double *p, const double *r)
         *
         * SysV: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
         *       8(%rsp) = r
         */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    48(%rsp), %r10          /* r  (8th argument; 5 pushes) */
        leaq    0(,%rdi,8), %rbx        /* rowsize in bytes = m*8        */
        movq    %rdx, %r12              /* A  (running row pointer)      */
        movq    %rcx, %r13              /* s  (fixed base)               */
        movq    %r9,  %r14              /* p  (fixed base)               */
        movq    %r8,  %r15              /* q  (running pointer)          */

        movq    %rbx, %rax
        andq    $-32, %rax              /* bytes covered by 32B chunks   */
        leaq    -32(%rax), %r11         /* limit for 64B loop (may be<0) */

        /* ---------- s[0 .. m-1] = 0.0 ---------- */
        vxorpd  %ymm3, %ymm3, %ymm3
        xorl    %edi, %edi
        cmpq    %r11, %rdi
        jge     .Lz32
.Lz64:
        vmovupd %ymm3, (%r13,%rdi)
        vmovupd %ymm3, 32(%r13,%rdi)
        addq    $64, %rdi
        cmpq    %r11, %rdi
        jl      .Lz64
.Lz32:
        cmpq    %rax, %rdi
        jge     .Lztail
        vmovupd %ymm3, (%r13,%rdi)
        addq    $32, %rdi
.Lztail:
        cmpq    %rbx, %rdi
        jge     .Lrows
        vmovsd  %xmm3, (%r13,%rdi)
        addq    $8, %rdi
        jmp     .Lztail

        /* ---------- for (i = 0; i < n; ++i) ---------- */
.Lrows:
        testq   %rsi, %rsi
        jle     .Ldone
.Lrow:
        vmovsd  (%r10), %xmm0
        vbroadcastsd %xmm0, %ymm10      /* ymm10 = r[i] everywhere     */

        xorl    %edi, %edi
        vxorpd  %ymm6, %ymm6, %ymm6     /* q accumulators (2 streams)  */
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm12, %xmm12, %xmm12  /* scalar tail q accumulator   */

        cmpq    %r11, %rdi
        jge     .Lv32

        /* 8 elements per iteration */
.Lv64:
        vmovupd (%r12,%rdi), %ymm0      /* A row, words 0..3           */
        vmovupd 32(%r12,%rdi), %ymm1    /* A row, words 4..7           */
        vmovupd (%r13,%rdi), %ymm2      /* s, words 0..3               */
        vmovupd 32(%r13,%rdi), %ymm3    /* s, words 4..7               */
        vmovupd (%r14,%rdi), %ymm4      /* p, words 0..3               */
        vmovupd 32(%r14,%rdi), %ymm5    /* p, words 4..7               */

        vmulpd  %ymm10, %ymm0, %ymm8    /* r[i] * A                    */
        vmulpd  %ymm10, %ymm1, %ymm9
        vaddpd  %ymm8, %ymm2, %ymm2     /* s += r[i] * A               */
        vaddpd  %ymm9, %ymm3, %ymm3
        vmovupd %ymm2, (%r13,%rdi)
        vmovupd %ymm3, 32(%r13,%rdi)

        vmulpd  %ymm4, %ymm0, %ymm0     /* A * p                       */
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm6, %ymm6     /* accumulate q[i]             */
        vaddpd  %ymm1, %ymm7, %ymm7

        addq    $64, %rdi
        cmpq    %r11, %rdi
        jl      .Lv64

        /* leftover full 4-element chunk (if any) */
.Lv32:
        cmpq    %rax, %rdi
        jge     .Lstail
        vmovupd (%r12,%rdi), %ymm0
        vmovupd (%r13,%rdi), %ymm2
        vmovupd (%r14,%rdi), %ymm4
        vmulpd  %ymm10, %ymm0, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rdi)
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm6, %ymm6
        addq    $32, %rdi

        /* up to 3 tail elements */
.Lstail:
        cmpq    %rbx, %rdi
        jge     .Lsum
        vmovsd  (%r12,%rdi), %xmm0
        vmovsd  (%r13,%rdi), %xmm1
        vmulsd  %xmm10, %xmm0, %xmm2    /* r[i] * A                    */
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%r13,%rdi)      /* s[j] += r[i]*A              */
        vmovsd  (%r14,%rdi), %xmm3
        vmulsd  %xmm3, %xmm0, %xmm4     /* A * p                       */
        vaddsd  %xmm4, %xmm12, %xmm12
        addq    $8, %rdi
        jmp     .Lstail

        /* horizontal sum -> q[i] = 0 */
.Lsum:
        vaddpd  %ymm7, %ymm6, %ymm6
        vextractf128 $1, %ymm6, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vaddsd  %xmm12, %xmm6, %xmm6
        vmovsd  %xmm6, (%r15)

        addq    %rbx, %r12              /* next row of A               */
        addq    $8, %r10                /* next r[i]                   */
        addq    $8, %r15                /* next q[i]                   */
        decq    %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
