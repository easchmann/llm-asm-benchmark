/* trmm: B = alpha * A^T * B
 *   A : m x m, row-major, unit lower triangular (only strict lower part used)
 *   B : m x n, row-major, overwritten
 *
 * result(i,j) = alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j) )
 *
 * Rows of B are updated in increasing i order; row i only reads rows k > i,
 * which have not been touched yet, so the update is safe in place.
 *
 * System V AMD64: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vbroadcastsd %xmm0, %ymm15       /* alpha in all lanes            */

        mov     %rcx, %rbx               /* rbx = &B[i*n]  (i = 0)        */
        mov     %rsi, %r9
        shl     $3, %r9                  /* r9  = n*8  (B row stride)     */
        mov     %rdi, %r10
        shl     $3, %r10                 /* r10 = m*8  (A row stride)     */
        lea     (%rdx,%r10), %rcx        /* rcx = &A[(i+1)*m + i], i = 0  */
        mov     %rdi, %r8                /* r8  = rows remaining = m      */

/* ---------------- outer loop over i ---------------- */
.Louter:
        mov     %r8, %r15
        dec     %r15                     /* r15 = kcount = m-1-i          */
        lea     (%rbx,%r9), %rax         /* rax = &B[(i+1)*n]             */

        mov     %rbx, %r12               /* dest pointer (row i)          */
        mov     %rax, %r13               /* base source pointer (row i+1) */
        mov     %r9,  %rdx               /* bytes left in the row         */

/* ---- blocks of 8 doubles ---- */
.Lj8:
        cmp     $64, %rdx
        jb      .Lj4chk

        vmovupd (%r12), %ymm0
        vmovupd 32(%r12), %ymm1
        mov     %r15, %rsi
        test    %rsi, %rsi
        jz      .Lj8store
        mov     %r13, %r14
        mov     %rcx, %rdi
.Lk8:
        vbroadcastsd (%rdi), %ymm2
        vmovupd (%r14), %ymm3
        vmovupd 32(%r14), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        add     %r9, %r14
        add     %r10, %rdi
        dec     %rsi
        jnz     .Lk8
.Lj8store:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%r12)
        vmovupd %ymm1, 32(%r12)
        add     $64, %r12
        add     $64, %r13
        sub     $64, %rdx
        jmp     .Lj8

/* ---- one block of 4 doubles ---- */
.Lj4chk:
        cmp     $32, %rdx
        jb      .Lj1chk

        vmovupd (%r12), %ymm0
        mov     %r15, %rsi
        test    %rsi, %rsi
        jz      .Lj4store
        mov     %r13, %r14
        mov     %rcx, %rdi
.Lk4:
        vbroadcastsd (%rdi), %ymm2
        vmulpd  (%r14), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     %r9, %r14
        add     %r10, %rdi
        dec     %rsi
        jnz     .Lk4
.Lj4store:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r12)
        add     $32, %r12
        add     $32, %r13
        sub     $32, %rdx

/* ---- scalar tail ---- */
.Lj1chk:
        test    %rdx, %rdx
        jz      .Lnextrow
.Lj1:
        vmovsd  (%r12), %xmm0
        mov     %r15, %rsi
        test    %rsi, %rsi
        jz      .Lj1store
        mov     %r13, %r14
        mov     %rcx, %rdi
.Lk1:
        vmovsd  (%rdi), %xmm2
        vmulsd  (%r14), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        add     %r9, %r14
        add     %r10, %rdi
        dec     %rsi
        jnz     .Lk1
.Lj1store:
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12)
        add     $8, %r12
        add     $8, %r13
        sub     $8, %rdx
        jnz     .Lj1

.Lnextrow:
        add     %r9, %rbx                /* next row of B                 */
        lea     8(%rcx,%r10), %rcx       /* &A[(i+2)*m + (i+1)]           */
        dec     %r8
        jnz     .Louter

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
