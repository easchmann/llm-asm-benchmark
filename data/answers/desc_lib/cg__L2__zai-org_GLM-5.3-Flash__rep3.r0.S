/* cg.S -- Conjugate gradient for the 7-point Laplacian with zero Dirichlet
 * boundary on an nx x ny x nz grid, iters steps, returns r_iters^T r_iters.
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work);
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI. No external calls.
 */

    .text
    .globl  cg
    .type   cg, @function
    .p2align 4
cg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    /* rsp = entry_rsp - 112.
     * entry_rsp+8 holds the 7th argument (work) => work at 120(%rsp).
     * Scratch slots:  0(%rsp) = rr,  8(%rsp) = iters, 16(%rsp) = b.
     * Callee-saved state:
     *   %rbp = nx   %rbx = nz   %r12 = ny   %r13 = ny*nz
     *   %r14 = n (nx*ny*nz)     %r15 = x pointer
     * work layout: [0,n) = r, [n,2n) = Ap, [2n,3n) = p. */

    mov     %rcx, 8(%rsp)           # iters
    mov     %r8, 16(%rsp)           # b

    mov     %rdi, %rbp              # nx
    mov     %rdx, %rbx              # nz
    mov     %rsi, %r12              # ny
    mov     %rsi, %r13
    imul    %rdx, %r13              # r13 = ny*nz
    mov     %rsi, %r14
    imul    %rdx, %r14
    imul    %rdi, %r14              # r14 = n

    mov     %r9, %r15               # x

    /* ---------------- r0 = b - A*x0 ---------------- */
    /* Ap = A*x, dst = work + n */
    mov     %r15, %r10              # src = x
    mov     %r14, %r11
    shl     $3, %r11
    add     120(%rsp), %r11         # dst = work + n*8
    call    spmv

    /* r = b - Ap */
    mov     120(%rsp), %rsi         # r slot
    mov     16(%rsp), %rdi          # b
    mov     120(%rsp), %rcx
    mov     %r14, %rdx
    shl     $3, %rdx
    add     %rdx, %rcx              # Ap
    mov     %r14, %rdx              # counter
.Lrinit:
    movsd   (%rdi), %xmm0
    subsd   (%rcx), %xmm0
    movsd   %xmm0, (%rsi)
    add     $8, %rdi
    add     $8, %rcx
    add     $8, %rsi
    dec     %rdx
    jnz     .Lrinit

    /* ---------------- p0 = r0 ---------------- */
    mov     120(%rsp), %rsi         # r
    mov     120(%rsp), %rdi
    mov     %r14, %rdx
    shl     $4, %rdx
    add     %rdx, %rdi              # p = work + 2n*8
    mov     %r14, %rdx
.Lpcopy:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rdx
    jnz     .Lpcopy

    /* ---------------- rr = r0 . r0 ---------------- */
    pxor    %xmm0, %xmm0
    mov     120(%rsp), %rsi
    mov     %r14, %rdx
.Lrr0:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    dec     %rdx
    jnz     .Lrr0
    movsd   %xmm0, (%rsp)

    /* ================= CG iterations ================= */
.Liter:
    cmpq    $0, 8(%rsp)
    je      .Ldone
    decq    8(%rsp)

    /* Ap = A*p */
    mov     %r14, %r8
    shl     $4, %r8
    mov     120(%rsp), %r10
    add     %r8, %r10               # src = p = work + 2n*8
    mov     %r14, %r8
    shl     $3, %r8
    mov     120(%rsp), %r11
    add     %r8, %r11               # dst = Ap = work + n*8
    call    spmv

    /* pAp = p . Ap */
    mov     %r14, %r8
    shl     $4, %r8
    mov     120(%rsp), %r10
    add     %r8, %r10               # p
    mov     %r14, %r8
    shl     $3, %r8
    mov     120(%rsp), %r11
    add     %r8, %r11               # Ap
    pxor    %xmm0, %xmm0
    mov     %r14, %rdx
.Lpap:
    movsd   (%r10), %xmm1
    mulsd   (%r11), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %r10
    add     $8, %r11
    dec     %rdx
    jnz     .Lpap
    movsd   (%rsp), %xmm3
    divsd   %xmm0, %xmm3            # alpha = rr / pAp

    /* x += alpha*p ;  r -= alpha*Ap ;  rrNew = r . r */
    pxor    %xmm0, %xmm0
    mov     120(%rsp), %rsi         # r
    mov     %r14, %rdx
.Lupd:
    movsd   %xmm3, %xmm1
    mulsd   (%r10), %xmm1           # alpha * p_i
    addsd   (%r15), %xmm1
    movsd   %xmm1, (%r15)           # x_i += alpha * p_i

    movsd   %xmm3, %xmm2
    mulsd   (%r11), %xmm2           # alpha * Ap_i
    movsd   (%rsi), %xmm4
    subsd   %xmm2, %xmm4
    movsd   %xmm4, (%rsi)           # r_i -= alpha * Ap_i
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0            # accumulate rrNew

    add     $8, %r15
    add     $8, %r10
    add     $8, %r11
    add     $8, %rsi
    dec     %rdx
    jnz     .Lupd

    mov     %r14, %r8               # reset x pointer
    shl     $3, %r8
    sub     %r8, %r15

    /* beta = rrNew / rr ;  rr = rrNew */
    movsd   %xmm0, %xmm5
    divsd   (%rsp), %xmm5
    movsd   %xmm0, (%rsp)

    /* p = r + beta*p */
    mov     %r14, %r8
    shl     $4, %r8
    mov     120(%rsp), %r10
    add     %r8, %r10               # p
    mov     120(%rsp), %rsi         # r
    mov     %r14, %rdx
.Lpupd:
    movsd   %xmm5, %xmm1
    mulsd   (%r10), %xmm1           # beta * p_i
    addsd   (%rsi), %xmm1
    movsd   %xmm1, (%r10)           # p_i = r_i + beta * p_i
    add     $8, %r10
    add     $8, %rsi
    dec     %rdx
    jnz     .Lpupd

    jmp     .Liter

.Ldone:
    movsd   (%rsp), %xmm0           # return r_iters^T r_iters
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cg, .-cg

/* ------------------------------------------------------------------
 * spmv: dst = A * src   (7-point Laplacian, zero Dirichlet boundary)
 *
 * Inputs (set by caller):
 *   %r10 = src pointer (n doubles)
 *   %r11 = dst pointer (n doubles), advanced past the end on return
 * Preconditions kept in callee-saved registers:
 *   %rbp = nx, %r12 = ny, %rbx = nz, %r13 = ny*nz, %r14 = n
 * Clobbers: %rax,%rcx,%rdx,%rsi,%rdi,%r8,%r9,%r10,%r11,%xmm0,%xmm1
 * ------------------------------------------------------------------ */
    .p2align 4
spmv:
    xor     %esi, %esi              # i = 0
.Lsi:
    xor     %edi, %edi              # j = 0
    mov     %rsi, %rdx
    imul    %r13, %rdx              #  plane offset = i*ny*nz
    add     %r10, %rdx              #  rdx = &src[i][0][0]
.Lsj:
    xor     %eax, %eax              #   k = 0
.Lsk:
    movsd   (%rdx,%rax,8), %xmm0    #   u
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1            #   2u
    addsd   %xmm1, %xmm0            #   3u
    addsd   %xmm0, %xmm0            #   6u

    test    %rax, %rax              #   k > 0  ->  - u[i][j][k-1]
    jz      1f
    subsd   -8(%rdx,%rax,8), %xmm0
1:
    lea     1(%rax), %r8            #   k < nz-1  ->  - u[i][j][k+1]
    cmp     %rbx, %r8
    jae     2f
    subsd   8(%rdx,%rax,8), %xmm0
2:
    test    %rdi, %rdi              #   j > 0  ->  - u[i][j-1][k]
    jz      3f
    mov     %rdx, %r9
    mov     %rbx, %rcx
    shl     $3, %rcx
    sub     %rcx, %r9
    subsd   (%r9,%rax,8), %xmm0
3:
    lea     1(%rdi), %r8            #   j < ny-1  ->  - u[i][j+1][k]
    cmp     %r12, %r8
    jae     4f
    mov     %rdx, %r9
    mov     %rbx, %rcx
    shl     $3, %rcx
    add     %rcx, %r9
    subsd   (%r9,%rax,8), %xmm0
4:
    test    %rsi, %rsi              #   i > 0  ->  - u[i-1][j][k]
    jz      5f
    mov     %r13, %rcx
    shl     $3, %rcx
    mov     %rdx, %r9
    sub     %rcx, %r9
    subsd   (%r9,%rax,8), %xmm0
5:
    lea     1(%rsi), %r8            #   i < nx-1  ->  - u[i+1][j][k]
    cmp     %rbp, %r8
    jae     6f
    mov     %r13, %rcx
    shl     $3, %rcx
    lea     (%rdx,%rcx), %r9
    subsd   (%r9,%rax,8), %xmm0
6:
    movsd   %xmm0, (%r11)
    add     $8, %r11
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lsk

    mov     %rbx, %r9               # advance to next row
    shl     $3, %r9
    add     %r9, %rdx
    inc     %rdi
    cmp     %r12, %rdi
    jb      .Lsj
    inc     %rsi
    cmp     %rbp, %rsi
    jb      .Lsi
    ret

    .section .note.GNU-stack,"",@progbits
