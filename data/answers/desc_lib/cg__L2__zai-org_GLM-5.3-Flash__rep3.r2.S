/* cg.S -- conjugate gradient for the 7-point Laplacian (zero Dirichlet
 * boundary) on an nx x ny x nz grid, iters steps; returns r^T r.
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work);
 *
 * Stack layout at function body (after 6 pushes and sub $40):
 *   entry_rsp was rsp at entry (return address at entry_rsp, i.e. 0(%rsp)
 *   before pushes).  Stack arguments start at entry_rsp + 8.
 *   After 6 pushes (48 bytes) and sub $40, rsp = entry_rsp - 88, so the
 *   first (and only) stack argument, `work`, is at 96(%rsp).
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI. No external calls.
 */

    .text
    .globl  cg
    .type   cg, @function
    .p2align 4

/* ------------------------------------------------------------------
 * SPMV macro:  dst[0..n) = A * src[0..n)
 *   %r10 = src pointer   %r11 = dst pointer (both clobbered)
 * Preserved inputs kept in callee-saved registers:
 *   %r12 = n, %r13 = ny*nz*8 (plane stride bytes),
 *   %r14 = nz*8 (row stride bytes), %r15 = ny, %rbp = nz,
 *   32(%rsp) = nx
 * Clobbers: %rax,%rdx,%rsi,%rdi,%r8,%r9,%r10,%r11,%xmm0,%xmm1
 * ------------------------------------------------------------------ */
.macro SPMV
    mov     32(%rsp), %r9           # nx
    xor     %esi, %esi              # i = 0
90:
    mov     %rsi, %rax
    imul    %r13, %rax              # byte offset of plane i
    lea     (%r10,%rax,1), %rdx     # rdx = &src[i][0][0]
    xor     %edi, %edi              # j = 0
91:
    xor     %eax, %eax              # k = 0
92:
    movsd   (%rdx,%rax,8), %xmm0    # u
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1            # 2u
    addsd   %xmm1, %xmm0            # 3u
    addsd   %xmm0, %xmm0            # 6u

    test    %rax, %rax              # k > 0  ->  - u[i][j][k-1]
    jz      93f
    subsd   -8(%rdx,%rax,8), %xmm0
93:
    lea     1(%rax), %r8            # k < nz-1  ->  - u[i][j][k+1]
    cmp     %rbp, %r8
    jae     94f
    subsd   8(%rdx,%rax,8), %xmm0
94:
    test    %rdi, %rdi              # j > 0  ->  - u[i][j-1][k]
    jz      95f
    mov     %rdx, %r8
    sub     %r14, %r8
    subsd   (%r8,%rax,8), %xmm0
95:
    lea     1(%rdi), %r8            # j < ny-1  ->  - u[i][j+1][k]
    cmp     %r15, %r8
    jae     96f
    lea     (%rdx,%r14,1), %r8
    subsd   (%r8,%rax,8), %xmm0
96:
    test    %rsi, %rsi              # i > 0  ->  - u[i-1][j][k]
    jz      97f
    mov     %rdx, %r8
    sub     %r13, %r8
    subsd   (%r8,%rax,8), %xmm0
97:
    mov     %rsi, %r8               # i < nx-1  ->  - u[i+1][j][k]
    inc     %r8
    cmp     %r9, %r8
    jae     98f
    lea     (%rdx,%r13,1), %r8
    subsd   (%r8,%rax,8), %xmm0
98:
    movsd   %xmm0, (%r11)
    add     $8, %r11
    inc     %rax
    cmp     %rbp, %rax              # k loop
    jb      92b

    add     %r14, %rdx              # next row (j)
    inc     %rdi
    cmp     %r15, %rdi
    jb      91b

    inc     %rsi                    # next plane (i)
    cmp     %r9, %rsi
    jb      90b
.endm

cg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp

    /* rsp = entry_rsp - 88; first stack argument (work) is at
     * entry_rsp + 8 = rsp + 96.
     * Locals: 0(%rsp) = rr, 8(%rsp) = iters, 16(%rsp) = x, 24(%rsp) = b,
     *         32(%rsp) = nx.
     * Callee-saved state:
     *   %rbx = work   %r12 = n   %r13 = ny*nz*8   %r14 = nz*8
     *   %r15 = ny     %rbp = nz
     * work layout: [0,n) = r,  [n,2n) = Ap,  [2n,3n) = p. */

    mov     %rcx, 8(%rsp)           # iters
    mov     %r9, 16(%rsp)           # x
    mov     %r8, 24(%rsp)           # b
    mov     %rdi, 32(%rsp)          # nx
    mov     96(%rsp), %rbx          # work  (first stack argument)

    mov     %rsi, %r15              # ny
    mov     %rdx, %rbp              # nz
    mov     %rdx, %r14
    shl     $3, %r14                # r14 = nz*8 (row stride, bytes)
    mov     %rsi, %r13
    imul    %rdx, %r13
    shl     $3, %r13                # r13 = ny*nz*8 (plane stride, bytes)
    mov     %rsi, %r12
    imul    %rdx, %r12
    imul    %rdi, %r12              # r12 = n

    /* ------------------ r0 = b - A*x0,  p0 = r0,  rr = r0.r0 ---------- */
    mov     16(%rsp), %r10          # src = x
    imul    $8, %r12, %r11
    add     %rbx, %r11              # dst = Ap = work + n
    SPMV

    mov     24(%rsp), %rdi          # b
    imul    $8, %r12, %rdx
    add     %rbx, %rdx              # Ap
    mov     %rbx, %rsi              # r
    mov     %r12, %rcx
.Lrinit:
    movsd   (%rdi), %xmm0
    subsd   (%rdx), %xmm0
    movsd   %xmm0, (%rsi)
    add     $8, %rdi
    add     $8, %rdx
    add     $8, %rsi
    dec     %rcx
    jnz     .Lrinit

    /* p0 = r0 */
    mov     %rbx, %rsi              # r
    imul    $16, %r12, %rdi
    add     %rbx, %rdi              # p = work + 2n
    mov     %r12, %rcx
.Lpcopy:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lpcopy

    /* rr = r0 . r0 */
    pxor    %xmm0, %xmm0
    mov     %rbx, %rsi
    mov     %r12, %rcx
.Lrr0:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    dec     %rcx
    jnz     .Lrr0
    movsd   %xmm0, (%rsp)           # rr

    /* ==================== CG iterations ==================== */
.Liter:
    cmpq    $0, 8(%rsp)
    je      .Ldone
    decq    8(%rsp)

    /* Ap = A*p */
    imul    $16, %r12, %r10
    add     %rbx, %r10              # src = p = work + 2n
    imul    $8, %r12, %r11
    add     %rbx, %r11              # dst = Ap = work + n
    SPMV

    /* pAp = p . Ap ;  alpha = rr / pAp */
    imul    $16, %r12, %r10
    add     %rbx, %r10              # p
    imul    $8, %r12, %r11
    add     %rbx, %r11              # Ap
    pxor    %xmm0, %xmm0
    mov     %r12, %rcx
.Lpap:
    movsd   (%r10), %xmm1
    mulsd   (%r11), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %r10
    add     $8, %r11
    dec     %rcx
    jnz     .Lpap
    movsd   (%rsp), %xmm3           # rr
    divsd   %xmm0, %xmm3            # alpha

    /* x += alpha*p ;  r -= alpha*Ap ;  rrNew = r . r */
    imul    $16, %r12, %r10
    add     %rbx, %r10              # p  (reset!)
    imul    $8, %r12, %r11
    add     %rbx, %r11              # Ap (reset!)
    mov     %rbx, %rsi              # r
    mov     16(%rsp), %rdi          # x
    pxor    %xmm0, %xmm0
    mov     %r12, %rcx
.Lupd:
    movsd   %xmm3, %xmm1
    mulsd   (%r10), %xmm1           # alpha * p_i
    addsd   (%rdi), %xmm1
    movsd   %xmm1, (%rdi)           # x_i += alpha * p_i

    movsd   %xmm3, %xmm2
    mulsd   (%r11), %xmm2           # alpha * Ap_i
    movsd   (%rsi), %xmm4
    subsd   %xmm2, %xmm4
    movsd   %xmm4, (%rsi)           # r_i -= alpha * Ap_i
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0            # accumulate rrNew

    add     $8, %r10
    add     $8, %r11
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Lupd

    /* beta = rrNew / rr ;  rr = rrNew */
    movsd   %xmm0, %xmm5            # rrNew
    divsd   (%rsp), %xmm5           # beta
    movsd   %xmm0, (%rsp)           # rr = rrNew

    /* p = r + beta*p */
    imul    $16, %r12, %r10
    add     %rbx, %r10              # p
    mov     %rbx, %rsi              # r
    mov     %r12, %rcx
.Lpupd:
    movsd   %xmm5, %xmm1
    mulsd   (%r10), %xmm1           # beta * p_i
    addsd   (%rsi), %xmm1
    movsd   %xmm1, (%r10)           # p_i = r_i + beta * p_i
    add     $8, %r10
    add     $8, %rsi
    dec     %rcx
    jnz     .Lpupd

    jmp     .Liter

.Ldone:
    movsd   (%rsp), %xmm0           # return r_iters^T r_iters
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cg, .-cg

    .section .note.GNU-stack,"",@progbits
