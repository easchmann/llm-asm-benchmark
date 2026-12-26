    .text
    .globl  bicg
    .type   bicg, @function

/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 * r (7th arg) loaded from 8(%rsp) into r10.
 *
 * A is n x m row-major.  Computes s = A^T r (length m) and q = A p (length n).
 * rdx points at the current row of A and advances by 8*m per row;
 * r10 (r) and r8 (q) advance by 8 per row; rsi counts remaining rows.
 * rax = column index j, r11 = m & -4.
 * ymm2 = row dot-product accumulator, ymm3 = broadcast r[i].
 * Only caller-saved registers are used.
 */
bicg:
    movq    8(%rsp), %r10           # r10 = r

    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = m & ~(m mod 4 part): largest multiple of 4 <= m

    /* ---- clear s (undefined on entry) ---- */
    xorl    %eax, %eax              # j = 0
    vxorpd  %ymm4, %ymm4, %ymm4
.Lclr_v:
    cmpq    %r11, %rax
    jge     .Lclr_s
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclr_v
.Lclr_s:
    cmpq    %rdi, %rax
    jge     .Lrow
    movq    $0, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lclr_s

    /* ---- main loop over rows i (rsi = remaining rows) ---- */
.Lrow:
    testq   %rsi, %rsi
    jle     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # q[i] accumulator = 0
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] in all 4 lanes
    xorl    %eax, %eax              # j = 0

    /* vector part: 4 columns at a time */
.Lrow_v:
    cmpq    %r11, %rax
    jge     .Lreduce
    vmovupd (%rdx,%rax,8), %ymm4    # ymm4 = A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # acc += A[i][j..j+3] * p[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5     # ymm5 = A[i][j..j+3] * r[i]
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)    # s[j..j+3] += A[i][j..j+3] * r[i]
    addq    $4, %rax
    jmp     .Lrow_v

    /* horizontal reduction of ymm2 into xmm0 */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm0     # xmm0 = sum of 4 lanes

    /* scalar tail */
.Lrow_s:
    cmpq    %rdi, %rax
    jge     .Lstore
    vmovsd  (%rdx,%rax,8), %xmm4    # xmm4 = A[i][j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0     # sum += A[i][j] * p[j]
    vmulsd  %xmm3, %xmm4, %xmm5     # low lane of xmm3 is r[i]
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)    # s[j] += A[i][j] * r[i]
    addq    $1, %rax
    jmp     .Lrow_s

.Lstore:
    vmovsd  %xmm0, (%r8)            # q[i] = sum
    leaq    (%rdx,%rdi,8), %rdx     # advance A by one row (8*m bytes)
    addq    $8, %r10                # advance r
    addq    $8, %r8                 # advance q
    decq    %rsi
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
