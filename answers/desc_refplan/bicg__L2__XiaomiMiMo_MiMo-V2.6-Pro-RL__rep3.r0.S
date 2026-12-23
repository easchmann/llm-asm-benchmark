
/* bicg(m, n, A, s, q, p, r)
 *
 *   s = A^T * r   (length m)
 *   q = A  * p    (length n)
 *
 * A is n x m, row-major: A[i][j] = A[i*m + j].
 *
 * Registers (System V):
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *   r10 = current r element, rdx = current row pointer,
 *   r11 = m & ~3 (vector length), rax = column index j.
 * Only caller-saved registers are used; no stack frame is created.
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %r10           /* r */
        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = m & ~3 */

        /* ---------- s := 0 (s is undefined on entry) ---------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
        testq   %r11, %r11
        jz      .Lclr_tail
.Lclr_vec:
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lclr_vec
.Lclr_tail:
        cmpq    %rdi, %rax
        jae     .Lrows
.Lclr_taillp:
        movq    $0, (%rcx,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lclr_taillp

        .p2align 4
        /* ---------- for each row i = 0 .. n-1 ---------- */
.Lrows:
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator for row dot with p */
        vbroadcastsd (%r10), %ymm3      /* r[i] in all 4 lanes            */
        xorq    %rax, %rax              /* j = 0 */

        testq   %r11, %r11
        jz      .Lreduce
        .p2align 4
.Lvec:                                  /* j += 4 */
        vmovupd (%rdx,%rax,8), %ymm4    /* A[i][j..j+3]            */
        vmulpd  (%r9,%rax,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2     /* dot  += A[i][j..] * p   */
        vmulpd  %ymm3, %ymm4, %ymm5
        vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, (%rcx,%rax,8)    /* s    += A[i][j..] * r[i] */
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lvec

        /* horizontal reduction of the 4 lane dot product */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm7
        vaddpd  %xmm7, %xmm2, %xmm7
        vhaddpd %xmm7, %xmm7, %xmm7     /* xmm7[0] = vector dot sum */

        /* scalar tail: j from r11 to m-1 */
.Ltail:
        cmpq    %rdi, %rax
        jae     .Lrow_done
        .p2align 4
.Ltaillp:
        vmovsd  (%rdx,%rax,8), %xmm5    /* A[i][j]                 */
        vmulsd  (%r9,%rax,8), %xmm5, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7     /* dot  += A[i][j] * p[j]  */
        vmulsd  %xmm3, %xmm5, %xmm6
        vaddsd  (%rcx,%rax,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%rcx,%rax,8)    /* s[j] += A[i][j] * r[i]  */
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Ltaillp

.Lrow_done:
        vmovsd  %xmm7, (%r8)            /* q[i] = row dot product  */
        leaq    (%rdx,%rdi,8), %rdx     /* next row: + 8*m bytes   */
        addq    $8, %r8
        addq    $8, %r10
        subq    $1, %rsi
        jnz     .Lrows

        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits

