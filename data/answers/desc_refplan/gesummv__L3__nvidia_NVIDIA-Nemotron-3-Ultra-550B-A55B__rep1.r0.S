/* gesummv: y = alpha*A*x + beta*B*x, tmp = A*x
   A, B: n x n row-major matrices; x, tmp, y: vectors of length n.
   System V AMD64 calling convention:
     rdi = n, xmm0 = alpha, xmm1 = beta,
     rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
*/
    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    /* rax = n & -4 (largest multiple of 4 <= n) */
    mov     %rdi, %rax
    and     $-4, %rax

    /* row_stride = 8*n bytes */
    lea     (%rdi,%rdi,4), %r12      # %r12 = 5*n
    lea     (%r12,%rdi,2), %r12      # %r12 = 7*n
    lea     (%r12,%rdi), %r12        # %r12 = 8*n  (shorter than shl $3, %rdi because we need n in %rdi)

    /* row index i = 0 */
    xor     %r10, %r10

.Louter:
    cmp     %rdi, %r10
    jge     .Lend

    /* clear accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2      # A-part sum
    vxorpd  %ymm3, %ymm3, %ymm3      # B-part sum

    /* vector loop over columns j = 0 .. rax-1 step 4 */
    xor     %r11, %r11
.Lvec:
    cmp     %rax, %r11
    jge     .Lscal

    vmovupd (%r8,%r11,8), %ymm4              # load 4 x elements
    vfmadd231pd (%rsi,%r11,8), %ymm4, %ymm2  # ymm2 += A_row * x
    vfmadd231pd (%rdx,%r11,8), %ymm4, %ymm3  # ymm3 += B_row * x
    add     $4, %r11
    jmp     .Lvec

/* scalar cleanup for remaining columns */
.Lscal:
    cmp     %rdi, %r11
    jge     .Lreduce

    vmovsd  (%r8,%r11,8), %xmm4              # x[j]
    vmovsd  (%rsi,%r11,8), %xmm5             # A[i][j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2              # accumulate A-part (low lane of xmm2)

    vmovsd  (%rdx,%r11,8), %xmm5             # B[i][j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3              # accumulate B-part (low lane of xmm3)

    inc     %r11
    jmp     .Lscal

/* horizontal reduction of ymm2 and ymm3 to scalars in xmm2, xmm3 */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2              # xmm2[0] = sum of 4 lanes

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3              # xmm3[0] = sum of 4 lanes

/* tmp[i] = (A*x)[i] */
    vmovsd  %xmm2, (%rcx,%r10,8)

/* y[i] = alpha*(A*x)[i] + beta*(B*x)[i] */
    vmulsd  %xmm0, %xmm2, %xmm2              # alpha * A-part
    vmulsd  %xmm1, %xmm3, %xmm3              # beta  * B-part
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

/* advance to next row */
    add     %r12, %rsi
    add     %r12, %rdx
    inc     %r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

    .size   gesummv, .-gesummv
