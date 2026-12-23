/* combo_matvec:
 *   out = a1 * (P xv) + b2 * (Q xv)
 *
 * System V AMD64 arguments:
 *   rdi = out
 *   rsi = Q      (const double *)
 *   xmm0 = b2
 *   rdx = n      (long)
 *   rcx = work   (double *, unused here)
 *   r8  = P      (const double *)
 *   xmm1 = a1
 *   r9  = xv     (const double *)
 *
 * P, Q are n x n column-major.  Strategy: zero out, then for each
 * column j do  out[i] += (a1*xv[j])*P(i,j) + (b2*xv[j])*Q(i,j),
 * vectorized 4 doubles at a time with AVX, scalar tail.
 */
    .text
    .globl  combo_matvec
    .type   combo_matvec, @function
combo_matvec:
    vbroadcastsd %xmm1, %ymm2        # ymm2 = a1 in all lanes
    vbroadcastsd %xmm0, %ymm3        # ymm3 = b2 in all lanes

    /* ---- zero out[0..n) ---- */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %r11d, %r11d             # i = 0
    movq    %rdx, %r10
    shrq    $2, %r10                 # n/4 vector blocks
    jz      .Lzero_tail
.Lzero_vloop:
    vmovupd %ymm4, (%rdi,%r11,8)
    addq    $4, %r11
    decq    %r10
    jnz     .Lzero_vloop
.Lzero_tail:
    movl    %edx, %r10d
    andl    $3, %r10d                # n & 3
    jz      .Lzero_done
.Lzero_sloop:
    vmovsd  %xmm4, (%rdi,%r11,8)
    incq    %r11
    decl    %r10d
    jnz     .Lzero_sloop
.Lzero_done:

    /* ---- accumulate matrix-vector products column by column ---- */
    xorl    %r10d, %r10d             # j = 0
    movq    %rsi, %rax               # rax = running Q column pointer
    movq    %r8,  %rcx               # rcx = running P column pointer
.Lcol_loop:
    vbroadcastsd (%r9,%r10,8), %ymm5 # xv[j]
    vmulpd  %ymm2, %ymm5, %ymm6      # ymm6 = a1*xv[j]
    vmulpd  %ymm3, %ymm5, %ymm7      # ymm7 = b2*xv[j]

    xorl    %r11d, %r11d             # i = 0
    movq    %rdx, %rsi               # rsi free scratch now
    shrq    $2, %rsi                 # n/4 vector blocks
    jz      .Lrow_tail
.Lrow_vloop:
    vmovupd (%rcx,%r11,8), %ymm0     # P(i..i+3, j)
    vmovupd (%rax,%r11,8), %ymm1     # Q(i..i+3, j)
    vmulpd  %ymm6, %ymm0, %ymm0      # a1*xv[j]*P(i,j)
    vmulpd  %ymm7, %ymm1, %ymm1      # b2*xv[j]*Q(i,j)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rdi,%r11,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0      # out += ...
    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    decq    %rsi
    jnz     .Lrow_vloop
.Lrow_tail:
    movl    %edx, %esi
    andl    $3, %esi                 # remaining rows
    jz      .Lnext_col
.Lrow_sloop:
    vmovsd  (%rcx,%r11,8), %xmm0
    vmovsd  (%rax,%r11,8), %xmm1
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdi,%r11,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    decl    %esi
    jnz     .Lrow_sloop
.Lnext_col:
    leaq    (%rcx,%rdx,8), %rcx      # advance P to next column
    leaq    (%rax,%rdx,8), %rax      # advance Q to next column
    incq    %r10
    cmpq    %rdx, %r10
    jb      .Lcol_loop

    vzeroupper
    ret
    .size   combo_matvec, .-combo_matvec
