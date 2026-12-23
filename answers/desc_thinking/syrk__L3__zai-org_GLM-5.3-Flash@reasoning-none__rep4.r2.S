/* call-id: 396096 */
/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * For 0 <= j <= i < n (lower triangle of C including the diagonal):
 *     C[i][j] = beta*C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k]
 * Entries with j > i are left unchanged.  C is an n x n matrix (row stride
 * n), A is an n x m matrix (row stride m), both row-major.
 *
 * Design notes: the dot product runs over k in strictly ascending order
 * with a single scalar xmm accumulator (plain mulsd/addsd, no FMA and no
 * ymm state), exactly like the naive reference computation, so the result
 * is robust for any runtime m >= 1 and no read ever leaves the current A
 * rows.  No calls, no writes outside the lower triangle of C.
 *
 * Register plan:
 *   r8  = &C[i][0]        r9  = &A[i][0]       r12 = i
 *   r11 = &C[i][j]        r10 = &A[j][0]       r13 = columns left in row i
 *   rbp = k (dot loop)    rax = 8*k (byte offset into the A rows)
 *   xmm15 = alpha         xmm14 = beta         xmm0 = accumulator
 *
 * System V AMD64:  n=%rdi  m=%rsi  alpha=%xmm0  beta=%xmm1  C=%rdx  A=%rcx
 */
        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        endbr64
        push    %rbx                    # callee-saved registers
        push    %rbp
        push    %r12
        push    %r13
        sub     $8, %rsp                # re-align stack to 16 bytes

        vmovapd %xmm0, %xmm15           # xmm15 = alpha
        vmovapd %xmm1, %xmm14           # xmm14 = beta

        mov     %rdx, %r8               # r8 = &C[i][0]
        mov     %rcx, %r9               # r9 = &A[i][0]
        xor     %r12, %r12              # i = 0
        jmp     .Lchk

.Lrow:
        mov     %r8, %r11               # r11 = &C[i][0]
        mov     %rcx, %r10              # r10 = &A[j][0] with j = 0
        lea     1(%r12), %r13           # row i updates columns j = 0..i

.Lcol:
        # dot = sum_k A[i][k] * A[j][k], k ascending, single accumulator
        mov     %rsi, %rbp              # k = m
        xor     %eax, %eax              # rax = byte offset 8*k
        vxorpd  %xmm0, %xmm0, %xmm0     # acc = +0.0
        test    %rbp, %rbp
        je      .Ldone
.Lk:
        vmovsd  (%r9,%rax), %xmm1       # A[i][k]
        vmovsd  (%r10,%rax), %xmm5      # A[j][k]
        vmulsd  %xmm5, %xmm1, %xmm1     # product
        vaddsd  %xmm1, %xmm0, %xmm0     # acc += product
        add     $8, %rax
        dec     %rbp
        jne     .Lk

.Ldone:
        # C[i][j] = beta*C[i][j] + alpha*dot
        vmulsd  %xmm15, %xmm0, %xmm0    # alpha * dot
        vmovsd  (%r11), %xmm2           # C[i][j]
        vmulsd  %xmm14, %xmm2, %xmm2    # beta * C[i][j]
        vaddsd  %xmm0, %xmm2, %xmm2     # beta*C[i][j] + alpha*dot
        vmovsd  %xmm2, (%r11)           # store

        add     $8, %r11                # r11 = &C[i][j+1]
        lea     (%r10,%rsi,8), %r10     # r10 = &A[j+1][0]
        dec     %r13
        jne     .Lcol

        lea     (%r8,%rdi,8), %r8       # next C row start (stride n doubles)
        lea     (%r9,%rsi,8), %r9       # next A row start (stride m doubles)
        inc     %r12
.Lchk:
        cmp     %rdi, %r12
        jb      .Lrow

        vzeroupper
        add     $8, %rsp
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
