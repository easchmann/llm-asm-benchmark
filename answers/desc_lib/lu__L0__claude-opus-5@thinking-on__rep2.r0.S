/* LU decomposition with partial pivoting (row-major), x86-64 / AVX
 *
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv  ->  rax = info
 *
 * call-id: 637910
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r8               /* n                      */
        leaq    0(,%r8,8), %r9          /* row stride in bytes    */
        xorl    %eax, %eax              /* info = 0               */
        xorl    %ecx, %ecx              /* k = 0                  */
        vmovsd  .LCabs(%rip), %xmm7     /* |x| mask               */

/* ---------------- main k loop ---------------- */
.Lk:
        cmpq    %r8, %rcx
        jge     .Ldone

        movq    %rcx, %r10
        imulq   %r9, %r10
        addq    %rsi, %r10              /* r10 = &A[k][0]         */
        leaq    (%r10,%rcx,8), %r11     /* r11 = &A[k][k]         */

/* ---- pivot search: p = argmax |A[i][k]|, i = k..n-1 ---- */
        movq    %rcx, %rbx              /* p = k                  */
        vmovsd  (%r11), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     /* best = |A[k][k]|       */
        leaq    1(%rcx), %rdi           /* i = k+1                */
        movq    %r11, %r12              /* &A[i-1][k]             */
.Lps:
        cmpq    %r8, %rdi
        jge     .Lpsd
        addq    %r9, %r12               /* &A[i][k]               */
        vmovsd  (%r12), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1           /* |A[i][k]| > best ?     */
        jbe     .Lpsn                   /* unordered -> not >     */
        vmovapd %xmm1, %xmm0
        movq    %rdi, %rbx
.Lpsn:
        incq    %rdi
        jmp     .Lps
.Lpsd:
        movq    %rbx, (%rdx,%rcx,8)     /* ipiv[k] = p            */

/* ---- pivot row base, zero test ---- */
        movq    %rbx, %r13
        imulq   %r9, %r13
        addq    %rsi, %r13              /* r13 = &A[p][0]         */
        vmovsd  (%r13,%rcx,8), %xmm2    /* A[p][k]                */
        vxorpd  %xmm3, %xmm3, %xmm3
        vucomisd %xmm3, %xmm2
        jp      .Lnz                    /* NaN  -> != 0.0 is true */
        jne     .Lnz
        /* A[p][k] == 0.0 */
        testq   %rax, %rax
        jnz     .Lupd
        leaq    1(%rcx), %rax           /* info = k+1             */
        jmp     .Lupd

.Lnz:
/* ---- row swap if needed ---- */
        cmpq    %rcx, %rbx
        je      .Lnoswap
        xorl    %edi, %edi              /* j = 0                  */
.Lsw:
        vmovsd  (%r10,%rdi,8), %xmm4
        vmovsd  (%r13,%rdi,8), %xmm5
        vmovsd  %xmm5, (%r10,%rdi,8)
        vmovsd  %xmm4, (%r13,%rdi,8)
        incq    %rdi
        cmpq    %r8, %rdi
        jl      .Lsw
.Lnoswap:

/* ---- scale column below diagonal ---- */
        vmovsd  (%r11), %xmm0           /* A[k][k]                */
        leaq    1(%rcx), %rdi           /* i = k+1                */
        movq    %r11, %r12
.Ldiv:
        cmpq    %r8, %rdi
        jge     .Lupd
        addq    %r9, %r12               /* &A[i][k]               */
        vmovsd  (%r12), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12)
        incq    %rdi
        jmp     .Ldiv

/* ---- trailing submatrix update ---- */
.Lupd:
        movq    %r8, %r14
        subq    %rcx, %r14
        decq    %r14                    /* m = n-k-1              */
        jle     .Lknext

        leaq    8(%r11), %r15           /* &A[k][k+1]             */
        movq    %r11, %r12              /* walks &A[i][k]         */
        movq    %r14, %rdi              /* row counter            */
.Li:
        addq    %r9, %r12               /* &A[i][k]               */
        vbroadcastsd (%r12), %ymm0      /* l = A[i][k]            */
        leaq    8(%r12), %rbx           /* dst = &A[i][k+1]       */
        movq    %r15, %r13              /* src = &A[k][k+1]       */
        movq    %r14, %rbp              /* remaining j            */

.Ljv8:
        cmpq    $8, %rbp
        jl      .Ljv4
        vmovupd (%r13), %ymm1
        vmovupd 32(%r13), %ymm3
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd (%rbx), %ymm2
        vmovupd 32(%rbx), %ymm4
        vsubpd  %ymm1, %ymm2, %ymm2
        vsubpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm2, (%rbx)
        vmovupd %ymm4, 32(%rbx)
        addq    $64, %r13
        addq    $64, %rbx
        subq    $8, %rbp
        jmp     .Ljv8

.Ljv4:
        cmpq    $4, %rbp
        jl      .Ljt
        vmovupd (%r13), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%rbx), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx)
        addq    $32, %r13
        addq    $32, %rbx
        subq    $4, %rbp

.Ljt:
        testq   %rbp, %rbp
        jz      .Lin
.Ljs:
        vmovsd  (%r13), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rbx), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx)
        addq    $8, %r13
        addq    $8, %rbx
        decq    %rbp
        jnz     .Ljs
.Lin:
        decq    %rdi
        jnz     .Li

.Lknext:
        incq    %rcx
        jmp     .Lk

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lu, .-lu

        .section .rodata
        .align  16
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
