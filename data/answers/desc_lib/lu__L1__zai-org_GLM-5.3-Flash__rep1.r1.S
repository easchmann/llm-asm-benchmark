/*  long lu(long n, double *A, long *ipiv)
 *
 *  LU factorization with partial pivoting, row-major storage.
 *  A[i][j] = A[i*n + j].  ipiv[k] = pivot row chosen for column k.
 *  Returns info = first pivot index k+1 (1-based) for which the largest
 *  |A[i][k]| over i >= k is exactly zero, or 0.
 *
 *  System V AMD64, GNU assembler, AT&T syntax.  Uses AVX/AVX2 (128/256-bit).
 *  Callee-saved registers pushed: rbp, rbx, r12-r15 (all popped back).
 */

    .text
    .globl lu
    .type lu, @function

lu:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14            /* r14 = n */
    movq %rsi, %r15            /* r15 = A */
    movq %rdx, %r13            /* r13 = ipiv */
    xorl %r12d, %r12d          /* r12 = info = 0 */
    xorl %ebx, %ebx            /* rbx = k = 0 */

.Lkloop:
    cmpq %r14, %rbx
    jge .Lkdone

    /* ---- pivot search: p = smallest i >= k with maximal |A[i][k]| ---- */
    movq %rbx, %r8
    imulq %r14, %r8            /* r8 = k*n */
    movq %r8, %rax
    addq %rbx, %rax            /* rax = k*n + k */
    vmovsd (%r15,%rax,8), %xmm0
    vandpd .Labs(%rip), %xmm0, %xmm0
    vmovapd %xmm0, %xmm1       /* xmm1 = best = |A[k][k]| */
    movq %rbx, %rbp            /* rbp = p = k */
    leaq 1(%rbx), %rcx
.Lpscan:
    cmpq %r14, %rcx
    jge .Lpscan_end
    movq %rcx, %rax
    imulq %r14, %rax
    addq %rbx, %rax            /* rax = i*n + k */
    vmovsd (%r15,%rax,8), %xmm0
    vandpd .Labs(%rip), %xmm0, %xmm0
    vcomisd %xmm1, %xmm0       /* candidate vs best */
    jbe .Lpscan_step           /* strict > keeps smallest index */
    vmovapd %xmm0, %xmm1
    movq %rcx, %rbp            /* p = i */
.Lpscan_step:
    incq %rcx
    jmp .Lpscan
.Lpscan_end:
    movq %rbp, (%r13,%rbx,8)   /* ipiv[k] = p */

    /* ---- load A[p][k], test for exactly zero ---- */
    movq %rbp, %rax
    imulq %r14, %rax           /* rax = p*n */
    movq %rbx, %rcx
    addq %rax, %rcx            /* rcx = p*n + k */
    vmovsd (%r15,%rcx,8), %xmm0
    movq %xmm0, %rdx           /* bit pattern of A[p][k] */
    testq %rdx, %rdx           /* bits zero <=> +/-0.0 */
    jz .Lzeropiv

    /* ---- pivot nonzero: swap rows k and p (all n columns) ---- */
    movq %r8, %rdi
    shlq $3, %rdi
    addq %r15, %rdi            /* rdi = &A[k][0] */
    movq %rax, %rsi
    shlq $3, %rsi
    addq %r15, %rsi            /* rsi = &A[p][0] */
    movq %r14, %rdx
.Lswap8:
    movq (%rdi), %rax
    movq (%rsi), %rcx
    movq %rcx, (%rdi)
    movq %rax, (%rsi)
    addq $8, %rdi
    addq $8, %rsi
    decq %rdx
    jnz .Lswap8

    /* ---- divide A[i][k] by A[k][k] for i = k+1 .. n-1 ---- */
    movq %rbx, %rax
    addq %r8, %rax             /* rax = k*n + k */
    vmovsd (%r15,%rax,8), %xmm0 /* pivot value A[k][k] (post-swap) */
    movq %r8, %rax
    addq %r14, %rax
    addq %rbx, %rax            /* rax = (k+1)*n + k */
    leaq (%r15,%rax,8), %rdx   /* rdx = &A[k+1][k] */
    movq %r14, %rax
    shlq $3, %rax              /* rax = row stride in bytes = 8*n */
    movq %r14, %rdi
    subq %rbx, %rdi
    decq %rdi                  /* count = n - k - 1 */
    jz .Lelim
.Ldivloop:
    vmovsd (%rdx), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq %rax, %rdx
    decq %rdi
    jnz .Ldivloop
    jmp .Lelim

    /* ---- pivot zero: record info = k+1 once; the rank-1 update
            loop is still executed, as specified ---- */
.Lzeropiv:
    testq %r12, %r12
    jnz .Lelim
    leaq 1(%rbx), %r12

.Lelim:
    movq %r14, %r10
    subq %rbx, %r10
    decq %r10                  /* r10 = L = n - k - 1 (rows and columns) */
    jle .Lnextk

    /* r9 = &A[k][k+1] (row k, trailing part) */
    movq %r8, %rax
    addq %rbx, %rax
    incq %rax                  /* rax = k*n + k + 1 */
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %r9

    /* rdx = &A[k+1][k] */
    movq %r8, %rax
    addq %r14, %rax
    addq %rbx, %rax            /* rax = (k+1)*n + k */
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %rdx

    movq %r14, %r11
    shlq $3, %r11              /* r11 = row stride in bytes */
    movq %r10, %rdi            /* rdi = row count n - k - 1 */

.Li_loop:
    vbroadcastsd (%rdx), %ymm3 /* m = A[i][k] in all lanes */
    movq %rdx, %rsi
    addq $8, %rsi              /* rsi = &A[i][k+1] */
    movq %r9, %r8              /* r8 = &A[k][k+1] (advancing) */

    /* 4 doubles per iteration */
    movq %r10, %rax
    shrq $2, %rax
    jz .Lpairs
.Lquad:
    vmovupd (%rsi), %ymm0
    vmovupd (%r8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    addq $32, %r8
    decq %rax
    jnz .Lquad
.Lpairs:
    /* 2 doubles per iteration */
    movq %r10, %rax
    andq $3, %rax
    shrq $1, %rax
    jz .Lsingle
.Lpair:
    vmovupd (%rsi), %xmm0
    vmovupd (%r8), %xmm1
    vmulpd %xmm3, %xmm1, %xmm1
    vsubpd %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rsi)
    addq $16, %rsi
    addq $16, %r8
    decq %rax
    jnz .Lpair
.Lsingle:
    /* single-double remainder */
    testq $1, %r10
    jz .Lrowdone
    vmovsd (%rsi), %xmm0
    vmovsd (%r8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
.Lrowdone:
    addq %r11, %rdx            /* advance rdx to &A[i+1][k] */
    decq %rdi
    jnz .Li_loop

.Lnextk:
    incq %rbx
    jmp .Lkloop

.Lkdone:
    vzeroupper
    movq %r12, %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size lu, .-lu

    .section .rodata
    .balign 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
