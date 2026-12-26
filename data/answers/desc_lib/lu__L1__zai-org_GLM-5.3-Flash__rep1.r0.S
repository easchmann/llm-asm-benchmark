/*  long lu(long n, double *A, long *ipiv)
 *
 *  LU factorization with partial pivoting, row-major storage.
 *  A[i][j] = A[i*n + j].  ipiv[k] = pivot row chosen for column k.
 *  Returns info = first pivot index k+1 (1-based) for which the largest
 *  |A[i][k]| over i >= k is exactly zero, or 0.
 *
 *  System V AMD64, GNU assembler, AT&T syntax.  Uses AVX/AVX2 (128/256-bit).
 */

    .text
    .globl lu
    .type lu, @function

lu:
    pushq %rbx
    pushq %rbp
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

    /* r8 = k*n */
    movq %rbx, %r8
    imulq %r14, %r8

    /* best = |A[k][k]|, p = k */
    movq %r8, %rax
    addq %rbx, %rax            /* rax = k*n + k */
    vmovsd (%r15,%rax,8), %xmm0
    vandpd .Labs(%rip), %xmm0, %xmm0
    vmovapd %xmm0, %xmm1
    movq %rbx, %rbp            /* rbp = p = k */

    /* pivot search: i = k+1 .. n-1, strict > keeps smallest index */
    leaq 1(%rbx), %rcx
.Lpsearch:
    cmpq %r14, %rcx
    jge .Lpdone
    movq %rcx, %rax
    imulq %r14, %rax           /* i*n */
    addq %rbx, %rax            /* i*n + k */
    vmovsd (%r15,%rax,8), %xmm0
    vandpd .Labs(%rip), %xmm0, %xmm0
    vcomisd %xmm1, %xmm0       /* compare candidate vs best */
    ja .Lpupd
.Lpstep:
    incq %rcx
    jmp .Lpsearch
.Lpupd:
    vmovapd %xmm0, %xmm1
    movq %rcx, %rbp
    jmp .Lpstep

.Lpdone:
    movq %rbp, (%r13,%rbx,8)   /* ipiv[k] = p */

    /* load A[p][k] = A[p*n + k] */
    movq %rbp, %rax
    imulq %r14, %rax           /* rax = p*n */
    movq %rax, %rdx
    addq %rbx, %rdx
    vmovsd (%r15,%rdx,8), %xmm0
    vmovq %xmm0, %rdx
    testq %rdx, %rdx           /* bit pattern zero <=> +/-0.0 */
    jz .Lzeropiv

    /* ---- pivot nonzero: swap rows k and p (all n columns) ---- */
    movq %r8, %rdi
    shlq $3, %rdi
    addq %r15, %rdi            /* rdi = &A[k][0] */
    movq %rax, %rsi
    shlq $3, %rsi
    addq %r15, %rsi            /* rsi = &A[p][0] */
    movq %r14, %rdx
    shrq $1, %rdx
    jz .Lswaptail
.Lswaploop:
    vmovupd (%rdi), %xmm0
    vmovupd (%rsi), %xmm1
    vmovupd %xmm0, (%rsi)
    vmovupd %xmm1, (%rdi)
    addq $16, %rdi
    addq $16, %rsi
    decq %rdx
    jnz .Lswaploop
.Lswaptail:
    testq $1, %r14
    jz .Lswapdone
    vmovsd (%rdi), %xmm0
    vmovsd (%rsi), %xmm1
    vmovsd %xmm0, (%rsi)
    vmovsd %xmm1, (%rdi)
.Lswapdone:

    /* ---- divide A[i][k] by A[k][k] for i = k+1 .. n-1 ---- */
    movq %r14, %rcx
    subq %rbx, %rcx
    decq %rcx                  /* count = n - k - 1 */
    jz .Lelim
    movq %r8, %rdx
    addq %r14, %rdx
    addq %rbx, %rdx
    shlq $3, %rdx
    addq %r15, %rdx            /* rdx = &A[k+1][k] */
    movq %r8, %rax
    addq %rbx, %rax
    shlq $3, %rax
    addq %r15, %rax            /* rax = &A[k][k] (pivot, post-swap) */
    vmovsd (%rax), %xmm0
    movq %r14, %r11
    shlq $3, %r11              /* r11 = n*8 (row stride in bytes) */
.Ldivloop:
    vmovsd (%rdx), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq %r11, %rdx
    decq %rcx
    jnz .Ldivloop
    jmp .Lelim

    /* ---- pivot zero: record info = k+1 once, then still do the
            rank-1 update loop (all multipliers are 0 in exact math,
            but the arithmetic is performed as specified) ---- */
.Lzeropiv:
    testq %r12, %r12
    jnz .Lelim
    leaq 1(%rbx), %r12

.Lelim:
    movq %r14, %r10
    subq %rbx, %r10
    decq %r10                  /* r10 = L = n - k - 1 */
    jz .Lnext_k

    /* r9 = &A[k][k+1] (row k, updated part) */
    movq %r8, %r9
    addq %rbx, %r9
    incq %r9
    shlq $3, %r9
    addq %r15, %r9

    movq %r14, %r11
    shlq $3, %r11              /* r11 = row stride in bytes */
    movq %r8, %rdx
    addq %r14, %rdx
    addq %rbx, %rdx
    shlq $3, %rdx
    addq %r15, %rdx            /* rdx = &A[k+1][k] */
    movq %r10, %rdi            /* rdi = i-loop count */

.Li_loop:
    vbroadcastsd (%rdx), %ymm3 /* m = A[i][k] in all lanes */
    movq %rdx, %rsi
    addq $8, %rsi              /* rsi = &A[i][k+1] */
    movq %r9, %r8              /* r8 = &A[k][k+1] (advancing) */

    /* 4 doubles per iteration (AVX) */
    movq %r10, %rcx
    shrq $2, %rcx
    jrcxz .Lskipy
.Ly_loop:
    vmovupd (%rsi), %ymm0
    vmovupd (%r8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    addq $32, %r8
    decq %rcx
    jnz .Ly_loop
.Lskipy:

    /* 2 doubles per iteration */
    movq %r10, %rcx
    andq $3, %rcx
    shrq $1, %rcx
    jrcxz .Lskipx
.Lx_loop:
    vmovupd (%rsi), %xmm0
    vmovupd (%r8), %xmm1
    vmulpd %xmm3, %xmm1, %xmm1
    vsubpd %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rsi)
    addq $16, %rsi
    addq $16, %r8
    decq %rcx
    jnz .Lx_loop
.Lskipx:

    /* single-double remainder */
    testq $1, %r10
    jz .Ladv_i
    vmovsd (%rsi), %xmm0
    vmovsd (%r8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
.Ladv_i:
    addq %r11, %rdx            /* advance to &A[i+1][k] */
    decq %rdi
    jnz .Li_loop

.Lnext_k:
    incq %rbx
    jmp .Lkloop

.Lkdone:
    movq %r12, %rax
    popq %r15
    popq %r14
    popq %r13
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .balign 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
