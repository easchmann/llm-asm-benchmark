/* gesummv: y = alpha*A*x + beta*B*x, tmp = A*x
   A, B: n x n row-major matrices; x, tmp, y: vectors of length n.
   System V AMD64 calling convention:
     rdi = n, xmm0 = alpha, xmm1 = beta,
     rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
   Uses AVX/AVX2 (no FMA, no AVX-512).
*/
    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    /* rax = n & -4 (largest multiple of 4 <= n) */
    mov     %rdi, %rax
    and     $-4, %rax

    /* row index i = 0 */
    xor     %r10, %r10

.Louter:
    cmp     %rdi, %r10
    jge     .Lend

    /* clear accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2      # A-part sum (vector)
    vxorpd  %ymm3, %ymm3, %ymm3      # B-part sum (vector)
    vxorpd  %xmm6, %xmm6, %xmm6      # A-part remainder sum (scalar)
    vxorpd  %xmm7, %xmm7, %xmm7      # B-part remainder sum (scalar)

    /* vector loop over columns j = 0 .. rax-1 step 4 */
    xor     %r11, %r11
.Lvec:
    cmp     %rax, %r11
    jge     .Lscal

    vmovupd (%r8,%r11,8), %ymm4              # load 4 x elements
    vmovupd (%rsi,%r11,8), %ymm5             # load 4 A elements
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2              # ymm2 += A_row * x

    vmovupd (%rdx,%r11,8), %ymm5             # load 4 B elements
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3              # ymm3 += B_row * x

    add     $4, %r11
    jmp     .Lvec

/* scalar cleanup for remaining columns */
.Lscal:
    cmp     %rdi, %r11
    jge     .Lreduce

    vmovsd  (%r8,%r11,8), %xmm4              # x[j]
    vmovsd  (%rsi,%r11,8), %xmm5             # A[i][j] (xmm5 free after vector loop)
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6              # accumulate A remainder in xmm6

    vmovsd  (%rdx,%r11,8), %xmm5             # B[i][j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7              # accumulate B remainder in xmm7

    inc     %r11
    jmp     .Lscal

/* horizontal reduction of ymm2 and ymm3 to scalars in xmm2, xmm3 */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2              # xmm2[0] = sum of 4 lanes
    vaddsd  %xmm6, %xmm2, %xmm2              # add A remainder

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3              # xmm3[0] = sum of 4 lanes
    vaddsd  %xmm7, %xmm3, %xmm3              # add B remainder

/* tmp[i] = (A*x)[i] */
    vmovsd  %xmm2, (%rcx,%r10,8)

/* y[i] = alpha*(A*x)[i] + beta*(B*x)[i] */
    vmulsd  %xmm0, %xmm2, %xmm2              # alpha * A-part
    vmulsd  %xmm1, %xmm3, %xmm3              # beta  * B-part
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

/* advance to next row: row stride = 8*n bytes */
    lea     (%rsi,%rdi,8), %rsi
    lea     (%rdx,%rdi,8), %rdx
    inc     %r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

    .size   gesummv, .-gesummv
