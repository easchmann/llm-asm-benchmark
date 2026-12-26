/*
 * long lu(long n, double *A, long *ipiv)
 *
 * In-place LU factorization with partial pivoting (row-major).
 *
 * Register allocation:
 *   %r12 = n           %r13 = A        %r14 = ipiv
 *   %rbx = k           %rbp = info     %r15 = p
 *   %r11 = 8*n (row stride in bytes)
 *   %r8  = &A[k*n]                      (base of row k)
 *   %rdi,%r10,%rsi,%r9 = scratch pointers, %rdx,%rax,%rcx = scratch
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

        movq    %rdi, %r12              /* n         */
        movq    %rsi, %r13              /* A         */
        movq    %rdx, %r14              /* ipiv      */
        xorl    %ebp, %ebp              /* info = 0  */
        leaq    (,%r12,8), %r11         /* row stride in bytes   */
        vmovupd .Labsmask(%rip), %xmm7  /* abs(x) mask           */
        xorl    %ebx, %ebx              /* k = 0     */

.Lkloop:                                /* for (k = 0; k < n; k++) */
        cmpq    %r12, %rbx
        jge     .Ldone

        movq    %rbx, %rax
        imulq   %r12, %rax              /* rax = k*n             */
        leaq    (%r13,%rax,8), %r8      /* r8  = &A[k*n]         */
        leaq    (%r8,%rbx,8), %rsi      /* rsi = &A[k*n+k]       */

        /* ---------------- partial pivot search ---------------- */
        vmovsd  (%rsi), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     /* running max |A[p*n+k]| */
        movq    %rbx, %r15              /* p = k                  */
        leaq    1(%rbx), %rcx           /* i = k+1                */
        movq    %rsi, %rdi              /* column cursor          */
.Lpscan:
        cmpq    %r12, %rcx
        jge     .Lpscan_done
        addq    %r11, %rdi              /* &A[i*n+k]              */
        vmovsd  (%rdi), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vcomisd %xmm0, %xmm1            /* NaN -> not taken       */
        jbe     .Lpnext                 /* strict '>' only        */
        vmovapd %xmm1, %xmm0
        movq    %rcx, %r15              /* p = i                  */
.Lpnext:
        incq    %rcx
        jmp     .Lpscan
.Lpscan_done:
        movq    %r15, (%r14,%rbx,8)     /* ipiv[k] = p            */

        /* r9 = &A[p*n], and test A[p*n+k] != 0.0 (exact: +-0.0 -> zero) */
        movq    %r15, %rdx
        imulq   %r12, %rdx
        leaq    (%r13,%rdx,8), %r9      /* r9 = &A[p*n]           */
        leaq    (%r9,%rbx,8), %rdx      /*     &A[p*n+k]          */
        movq    (%rdx), %rax
        movabsq $0x7fffffffffffffff, %rdx
        andq    %rdx, %rax              /* |bits| == 0  <=>  +-0.0 */
        jne     .Lnonzero

        /* ------------- zero pivot ------------- */
        testq   %rbp, %rbp
        jne     .Lupdate                /* if (!info) info = k+1  */
        leaq    1(%rbx), %rbp
        jmp     .Lupdate

.Lnonzero:
        /* ------------- swap rows k and p (only if p != k) ------------- */
        cmpq    %rbx, %r15
        je      .Ldivide
        movq    %r8, %rsi               /* row k                  */
        movq    %r9, %rdi               /* row p                  */
        movq    %r12, %rdx              /* n elements             */
.Lswap_vec:
        cmpq    $4, %rdx
        jl      .Lswap_sca
        vmovupd (%rsi), %ymm0
        vmovupd (%rdi), %ymm1
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm0, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rdx
        jmp     .Lswap_vec
.Lswap_sca:
        testq   %rdx, %rdx
        je      .Ldivide
.Lswap_sloop:
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rdi), %xmm1
        vmovsd  %xmm1, (%rsi)
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rdx
        jne     .Lswap_sloop

        /* --------- A[i*n+k] /= A[k*n+k]  for i = k+1 .. n-1 --------- */
.Ldivide:
        leaq    (%r8,%rbx,8), %rsi      /* &A[k*n+k]              */
        vmovsd  (%rsi), %xmm2           /* pivot value            */
        leaq    1(%rbx), %rcx           /* i = k+1                */
        leaq    (%r8,%r11), %r10
        leaq    (%r10,%rbx,8), %r10     /* &A[(k+1)*n + k]        */
.Ldiv_loop:
        cmpq    %r12, %rcx
        jge     .Lupdate
        vmovsd  (%r10), %xmm0
        vdivsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    %r11, %r10
        incq    %rcx
        jmp     .Ldiv_loop

        /* ------- A[i*n+j] -= A[i*n+k]*A[k*n+j]  (trailing update) ------- */
.Lupdate:
        leaq    1(%rbx), %rcx           /* i = k+1                */
        leaq    8(%r8,%rbx,8), %rdi     /* rdi = &A[k*n + k+1] (fixed) */
        leaq    (%rdi,%r11), %r10       /* r10 = &A[i*n + k+1]    */
.Liloop:
        cmpq    %r12, %rcx              /* i < n ?                 */
        jge     .Lknext
        movq    %r12, %rdx
        subq    %rbx, %rdx
        decq    %rdx                    /* rdx = n-k-1 elements   */
        vmovsd  -8(%r10), %xmm3         /* A[i*n+k]               */
        vbroadcastsd %xmm3, %ymm2       /* broadcast multiplier   */
        movq    %rdi, %rsi              /* cursor along row k     */
        movq    %r10, %r9               /* cursor along row i     */
        cmpq    $8, %rdx
        jl      .Lj4
.Lj8:
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm1
        vmovupd (%r9), %ymm4
        vmovupd 32(%r9), %ymm5
        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm2, %ymm1, %ymm1
        vsubpd  %ymm0, %ymm4, %ymm4
        vsubpd  %ymm1, %ymm5, %ymm5
        vmovupd %ymm4, (%r9)
        vmovupd %ymm5, 32(%r9)
        addq    $64, %rsi
        addq    $64, %r9
        subq    $8, %rdx
        cmpq    $8, %rdx
        jge     .Lj8
.Lj4:
        cmpq    $4, %rdx
        jl      .Lj1
        vmovupd (%rsi), %ymm0
        vmovupd (%r9), %ymm4
        vmulpd  %ymm2, %ymm0, %ymm0
        vsubpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%r9)
        addq    $32, %rsi
        addq    $32, %r9
        subq    $4, %rdx
.Lj1:
        testq   %rdx, %rdx
        je      .Ljdone
.Lj1_loop:
        vmovsd  (%rsi), %xmm0
        vmovsd  (%r9), %xmm4
        vmulsd  %xmm2, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9)
        addq    $8, %rsi
        addq    $8, %r9
        decq    %rdx
        jne     .Lj1_loop
.Ljdone:
        addq    %r11, %r10              /* next row i             */
        incq    %rcx
        jmp     .Liloop

.Lknext:
        incq    %rbx
        jmp     .Lkloop

.Ldone:
        movq    %rbp, %rax              /* return info            */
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
        .align  32
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
