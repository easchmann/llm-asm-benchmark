        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %rb12
        pushq   %rb13
        pushq   %rb14
        pushq   %rb15

        movq    48(%rsp), %rbx          /* rbx = r (7th argument)        */
        movq    %rdi, %r13              /* r13 = m                       */
        movq    %rsi, %r12              /* r12 = n (rows remaining)      */
        movq    %rdx, %r14              /* r14 = A (walks along rows)    */
        movq    %r9,  %r15              /* r15 = p (base)                */
        /* rcx = s base (kept), r8 = q (advancing)                       */

        /* ---------------- s := 0 ---------------------------------- */
        vxorpd  %ymm15, %ymm15, %ymm15
        movq    %rcx, %rdi              /* s write pointer               */
        movq    %r13, %rax              /* m                             */
        cmpq    $4, %rax
        jb      .Lzero_tail
.Lzero_loop:
        vmovupd %ymm15, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_loop
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero_scalar:
        movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzero_scalar
.Lzero_done:

        testq   %r12, %r12
        je      .Lexit

        /* ---------------- main loop over rows ---------------------- */
.Lrow:
        movq    %r13, %rax              /* k = m columns left            */
        movq    %rcx, %rdx              /* s pointer restart             */
        movq    %r15, %rdi              /* p pointer restart             */
        vxorpd  %ymm0, %ymm0, %ymm0     /* dot accumulator 0             */
        vxorpd  %ymm1, %ymm1, %ymm1     /* dot accumulator 1             */
        vxorpd  %xmm12, %xmm12, %xmm12  /* scalar tail accumulator       */
        vbroadcastsd (%rbx), %ymm9      /* ymm9 = r[i] in all 4 lanes    */

        cmpq    $8, %rax
        jb      .Lvec4

        .p2align 4
.Lvec8:                                 /* 8 columns per iteration       */
        vmovupd (%r14), %ymm2           /* a0 = A row[8k+0..3]           */
        vmovupd 32(%r14), %ymm3         /* a1 = A row[8k+4..7]           */
        vmovupd (%rdi), %ymm4           /* p0                            */
        vmovupd 32(%rdi), %ymm5         /* p1                            */
        vmulpd  %ymm4, %ymm2, %ymm4     /* a0*p0                         */
        vmulpd  %ymm5, %ymm3, %ymm5     /* a1*p1                         */
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd (%rdx), %ymm6           /* s chunks                      */
        vmovupd 32(%rdx), %ymm7
        vmulpd  %ymm9, %ymm2, %ymm2     /* a0*r[i]                       */
        vmulpd  %ymm9, %ymm3, %ymm3     /* a1*r[i]                       */
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        vmovupd %ymm6, (%rdx)
        vmovupd %ymm7, 32(%rdx)
        addq    $64, %r14
        addq    $64, %rdi
        addq    $64, %rdx
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lvec8

.Lvec4:                                 /* 4 columns per iteration       */
        cmpq    $4, %rax
        jb      .Ltail
        vmovupd (%r14), %ymm2
        vmovupd (%rdi), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd (%rdx), %ymm6
        vmulpd  %ymm9, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, (%rdx)
        addq    $32, %r14
        addq    $32, %rdi
        addq    $32, %rdx
        subq    $4, %rax

.Ltail:                                 /* 0..3 remaining columns        */
        testq   %rax, %rax
        jz      .Lreduce
.Ltail_loop:
        vmovsd  (%r14), %xmm2
        vmovsd  (%rdi), %xmm4
        vmulsd  %xmm4, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm12, %xmm12   /* dot tail                      */
        vmovsd  (%rdx), %xmm6
        vmulsd  %xmm9, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdx)           /* s[j] += A[i][j]*r[i]          */
        addq    $8, %r14
        addq    $8, %rdi
        addq    $8, %rdx
        decq    %rax
        jnz     .Ltail_loop

.Lreduce:                               /* horizontal sum -> q[i]        */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* 2 partials                    */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm12, %xmm0, %xmm0    /* plus scalar tail              */
        vmovsd  %xmm0, (%r8)

        addq    $8, %r8                 /* next row outputs/inputs       */
        addq    $8, %rbx
        decq    %r12
        jne     .Lrow

.Lexit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
