/* call-id: 531578 */
/* atax: y = A^T * (A * x)
 *   A is m x n row-major, x,y have n elements, tmp has m elements.
 *
 *   tmp[i] = sum_j A[i*n+j]*x[j]
 *   y[j]   = sum_i A[i*n+j]*tmp[i]
 *
 * Implemented fused, one pass over A (per row: dot product, then axpy
 * into y while the row is still hot in L1).  tmp is not needed.
 */

    .text
    .globl  atax
    .type   atax, @function

/* arguments:
 *   rdi = m        (used as down-counting row loop counter)
 *   rsi = n
 *   rdx = A        (copied to r11, then rdx = row stride in bytes)
 *   rcx = x
 *   r8  = y
 *   r9  = tmp      (unused -> reused as n8)
 * scratch: rax = j, r10 = n & ~3, r9 = n & ~7, r11 = current row pointer
 * no callee-saved registers are touched
 */

atax:
    testq   %rdi, %rdi
    jle     .Lret
    testq   %rsi, %rsi
    jle     .Lret

    movq    %rsi, %r10
    andq    $-4, %r10               /* n4 = n & ~3 */
    movq    %rsi, %r9
    andq    $-8, %r9                /* n8 = n & ~7 */

/* ---- y[0..n-1] = 0 ---------------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
    cmpq    %r10, %rax
    jae     .Lz4e
.Lz4:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lz4
.Lz4e:
    cmpq    %rsi, %rax
    jae     .Lzend
.Lz1:
    movq    $0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lz1
.Lzend:

/* ---- set up row pointer and stride ----------------------------------- */
    movq    %rdx, %r11              /* row = A */
    movq    %rsi, %rdx
    shlq    $3, %rdx                /* stride = n*8 bytes */

/* ---- for each row i ------------------------------------------------- */
.Lrow:
    /* ---- t = dot(row, x) ---- */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %eax, %eax
    cmpq    %r9, %rax
    jae     .Ldot8e
.Ldot8:
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd 32(%r11,%rax,8), %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %r9, %rax
    jb      .Ldot8
.Ldot8e:
    vaddpd  %ymm2, %ymm1, %ymm1
    /* at most one 4-wide block left before the scalar tail */
    cmpq    %r10, %rax
    jae     .Ldoth
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
.Ldoth:
    /* horizontal sum of ymm1 -> xmm0 */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm0
    /* scalar tail (0..3 elements) */
    cmpq    %rsi, %rax
    jae     .Ldote
.Ldot1:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ldot1
.Ldote:
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = t in all lanes */

    /* ---- y += t * row ---- */
    xorl    %eax, %eax
    cmpq    %r10, %rax
    jae     .Lax4e
.Lax4:
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lax4
.Lax4e:
    cmpq    %rsi, %rax
    jae     .Laxe
.Lax1:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lax1
.Laxe:

    addq    %rdx, %r11              /* next row */
    decq    %rdi
    jne     .Lrow

    vzeroupper
.Lret:
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
