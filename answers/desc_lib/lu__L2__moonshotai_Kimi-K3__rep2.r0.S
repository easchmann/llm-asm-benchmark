/* lu: LU factorization with partial pivoting.
 *
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A (row-major n x n, in/out), rdx = ipiv (n longs, out)
 *   returns k+1 for the first singular pivot k, or 0.
 *
 * System V ABI, AT&T syntax. Uses AVX (VEX-encoded) instructions only.
 */
    .text
    .globl lu
    .type  lu, @function

    .section .rodata
    .p2align 4
.Lfabsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
lu:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp                 /* scratch: (%rsp)=vec limit, 8(%rsp)=4*stride */

    mov  %rdi, %r12                /* r12 = n          */
    mov  %rsi, %r13                /* r13 = A          */
    mov  %rdx, %r14                /* r14 = ipiv       */
    mov  %rdi, %rsi
    shl  $3, %rsi                  /* rsi = row stride in bytes = 8*n */
    mov  %rsi, %rax
    shl  $2, %rax
    mov  %rax, 8(%rsp)             /* 8(%rsp) = 4 * stride */
    xor  %ebp, %ebp                /* rbp = return value = 0 */
    xor  %r15d, %r15d              /* r15 = k = 0      */

    vmovupd .Lfabsmask(%rip), %xmm15   /* fabs mask */

.Lkloop:
    cmp  %r12, %r15
    jge  .Lfinished

    /* r8 = &A[k][k], rcx = &A[k][0] */
    mov  %r15, %rax
    imul %r12, %rax                /* k*n */
    lea  (%r13,%rax,8), %rcx       /* row k base */
    lea  (%rcx,%r15,8), %r8        /* &A[k][k] */

    /* ---- pivot search: max |A[i][k]|, smallest i >= k ---- */
    vmovsd (%r8), %xmm0
    vandpd %xmm15, %xmm0, %xmm0    /* max = |A[k][k]| */
    mov  %r15, %r9                 /* p = k */
    mov  %r8, %rax                 /* running pointer to A[i][k] */
    lea  1(%r15), %rbx             /* i = k+1 */
.Lsearch:
    cmp  %r12, %rbx
    jge  .Lsearched
    add  %rsi, %rax
    vmovsd (%rax), %xmm1
    vandpd %xmm15, %xmm1, %xmm1    /* |A[i][k]| */
    vucomisd %xmm0, %xmm1          /* value vs max (unordered => not taken) */
    jbe  .Lkeepmax
    vmovaps %xmm1, %xmm0
    mov  %rbx, %r9                 /* strictly greater: new max, p = i */
.Lkeepmax:
    inc  %rbx
    jmp  .Lsearch
.Lsearched:
    mov  %r9, (%r14,%r15,8)        /* ipiv[k] = p */

    /* ---- interchange rows k and p ---- */
    cmp  %r9, %r15
    je   .Lnoswap
    mov  %r9, %rax
    imul %r12, %rax                /* p*n */
    lea  (%r13,%rax,8), %rax       /* rax = &A[p][0], rcx = &A[k][0] */
    xor  %ebx, %ebx                /* j = 0 */
.Lswap4:
    lea  4(%rbx), %rdx
    cmp  %r12, %rdx
    jg   .Lswap1
    vmovupd (%rcx,%rbx,8), %ymm0
    vmovupd (%rax,%rbx,8), %ymm1
    vmovupd %ymm1, (%rcx,%rbx,8)
    vmovupd %ymm0, (%rax,%rbx,8)
    add  $4, %rbx
    jmp  .Lswap4
.Lswap1:
    cmp  %r12, %rbx
    jge  .Lnoswap
    vmovsd (%rcx,%rbx,8), %xmm0
    vmovsd (%rax,%rbx,8), %xmm1
    vmovsd %xmm1, (%rcx,%rbx,8)
    vmovsd %xmm0, (%rax,%rbx,8)
    inc  %rbx
    jmp  .Lswap1
.Lnoswap:

    /* ---- pivot == 0 test (bitwise, so NaN is not treated as zero) ---- */
    vmovsd (%r8), %xmm0            /* pivot value (raw) */
    vandpd %xmm15, %xmm0, %xmm1
    vmovq  %xmm1, %rax
    test %rax, %rax
    jnz  .Lhavepivot
    /* singular column: record first such k, skip divide & update */
    test %rbp, %rbp
    jne  .Lskipstep
    lea  1(%r15), %rbp             /* ret = k+1 */
.Lskipstep:
    inc  %r15
    jmp  .Lkloop

.Lhavepivot:
    /* ---- A[i][k] /= pivot for i = k+1 .. n-1 ---- */
    mov  %r8, %rax
    lea  1(%r15), %rbx
.Ldivloop:
    cmp  %r12, %rbx
    jge  .Ldivided
    add  %rsi, %rax
    vmovsd (%rax), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1     /* xmm1 = xmm1 / pivot */
    vmovsd %xmm1, (%rax)
    inc  %rbx
    jmp  .Ldivloop
.Ldivided:

    /* ---- rank-1 update: A[i][j] -= A[i][k]*A[k][j], i,j = k+1..n-1 ---- */
    lea  (%r8,%rsi), %r11          /* r11 = &A[k+1][k] (column pointer) */
    lea  8(%r8), %r9               /* r9  = &A[k][k+1] (row k segment)  */
    mov  %r12, %r8
    sub  %r15, %r8
    dec  %r8                       /* r8 = m = n-k-1 */
    mov  %r8, %r10                 /* r10 = rows remaining */
    mov  %r8, %rax
    and  $-4, %rax
    mov  %rax, (%rsp)              /* (%rsp) = vector limit L = m & ~3 */

.Lupdrows:
    cmp  $4, %r10
    jl   .Lupd1
    /* process 4 rows per iteration */
    lea  8(%r11), %rdi             /* p0 = &A[i+0][k+1] */
    lea  (%rdi,%rsi), %rax         /* p1 = &A[i+1][k+1] */
    lea  (%rax,%rsi), %rdx         /* p2 = &A[i+2][k+1] */
    lea  (%rdx,%rsi), %rcx         /* p3 = &A[i+3][k+1] */
    vbroadcastsd -8(%rdi), %ymm1   /* c0 = A[i+0][k] */
    vbroadcastsd -8(%rax), %ymm2   /* c1 = A[i+1][k] */
    vbroadcastsd -8(%rdx), %ymm3   /* c2 = A[i+2][k] */
    vbroadcastsd -8(%rcx), %ymm4   /* c3 = A[i+3][k] */
    xor  %ebx, %ebx                /* j = 0 */
.Lu4vec:
    cmp  (%rsp), %rbx
    jge  .Lu4sc
    vmovupd (%r9,%rbx,8), %ymm0    /* U row chunk A[k][k+1+j .. +3] */
    vmulpd  %ymm0, %ymm1, %ymm5
    vmovupd (%rdi,%rbx,8), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi,%rbx,8)
    vmulpd  %ymm0, %ymm2, %ymm5
    vmovupd (%rax,%rbx,8), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rax,%rbx,8)
    vmulpd  %ymm0, %ymm3, %ymm5
    vmovupd (%rdx,%rbx,8), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%rbx,8)
    vmulpd  %ymm0, %ymm4, %ymm5
    vmovupd (%rcx,%rbx,8), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rbx,8)
    add  $4, %rbx
    jmp  .Lu4vec
.Lu4sc:
    cmp  %r8, %rbx
    jge  .Lu4next
    vmovsd  (%r9,%rbx,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  (%rdi,%rbx,8), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdi,%rbx,8)
    vmovsd  (%r9,%rbx,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  (%rax,%rbx,8), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax,%rbx,8)
    vmovsd  (%r9,%rbx,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%rdx,%rbx,8), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx,%rbx,8)
    vmovsd  (%r9,%rbx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%rcx,%rbx,8), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rbx,8)
    inc  %rbx
    jmp  .Lu4sc
.Lu4next:
    add  8(%rsp), %r11             /* column pointer += 4 rows */
    sub  $4, %r10
    jmp  .Lupdrows

.Lupd1:                            /* remaining 0..3 rows, one at a time */
    test %r10, %r10
    jle  .Lupddone
    vbroadcastsd (%r11), %ymm1     /* c = A[i][k] */
    lea  8(%r11), %rdi             /* p0 = &A[i][k+1] */
    xor  %ebx, %ebx
.Lu1vec:
    cmp  (%rsp), %rbx
    jge  .Lu1sc
    vmovupd (%r9,%rbx,8), %ymm0
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%rdi,%rbx,8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi,%rbx,8)
    add  $4, %rbx
    jmp  .Lu1vec
.Lu1sc:
    cmp  %r8, %rbx
    jge  .Lu1next
    vmovsd  (%r9,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdi,%rbx,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%rbx,8)
    inc  %rbx
    jmp  .Lu1sc
.Lu1next:
    add  %rsi, %r11
    dec  %r10
    jmp  .Lupd1

.Lupddone:
    inc  %r15
    jmp  .Lkloop

.Lfinished:
    mov  %rbp, %rax
    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    vzeroupper
    ret
    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
