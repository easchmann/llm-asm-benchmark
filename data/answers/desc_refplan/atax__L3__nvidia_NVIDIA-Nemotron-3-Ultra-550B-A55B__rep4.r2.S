.section .text
.globl atax
.type atax, @function
atax:
    /* Arguments:
       %rdi = m
       %rsi = n
       %rdx = A
       %rcx = x
       %r8  = y
       %r9  = tmp
    */

    /* %r11 = n rounded down to multiple of 4 */
    mov     %rsi, %r11
    and     $~3, %r11

    /* %rax = row stride in bytes = 8 * n */
    leaq    (,%rsi,8), %rax          /* %rax = n*8 */

    /* Clear y (vector part) */
    vxorpd  %ymm0, %ymm0, %ymm0     /* zero vector */
    xorq    %r10, %r10              /* j = 0 */
.Lclear_vec:
    cmpq    %r11, %r10
    jge     .Lclear_scal
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec

.Lclear_scal:
    cmpq    %rsi, %r10
    jge     .Lclear_done
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scal

.Lclear_done:

    /* Main loop over rows */
.Lrow_loop:
    /* Dot product: s = A[i] • x */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator = 0 */
    xorq    %r10, %r10              /* j = 0 */

.Lvec_dot:
    cmpq    %r11, %r10
    jge     .Lreduce_dot
    vmovupd (%rdx,%r10,8), %ymm2    /* load 4 elements of A[i] */
    vmovupd (%rcx,%r10,8), %ymm3    /* load 4 elements of x */
    vmulpd  %ymm3, %ymm2, %ymm2     /* multiply */
    vaddpd  %ymm2, %ymm1, %ymm1     /* accumulate */
    addq    $4, %r10
    jmp     .Lvec_dot

.Lreduce_dot:
    /* Reduce 4 lanes of ymm1 to a scalar in xmm1 */
    vextractf128 $1, %ymm1, %xmm2   /* upper 128 bits */
    vaddpd  %xmm2, %xmm1, %xmm1     /* add upper to lower */
    vhaddpd %xmm1, %xmm1, %xmm1     /* horizontal add: xmm1[0] = total sum */

.Lscal_dot:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2    /* A[i][j] */
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2 /* * x[j] */
    vaddsd  %xmm2, %xmm1, %xmm1     /* accumulate */
    incq    %r10
    jmp     .Lscal_dot

.Ldot_done:
    vmovsd  %xmm1, (%r9)            /* tmp[i] = s */

    /* Update y: y += A[i] * s */
    vbroadcastsd (%r9), %ymm2       /* broadcast s to 4 lanes */
    xorq    %r10, %r10              /* j = 0 */

.Lvec_update:
    cmpq    %r11, %r10
    jge     .Lscal_update
    vmovupd (%rdx,%r10,8), %ymm3    /* load A[i][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3     /* multiply by s */
    vmovupd (%r8,%r10,8), %ymm4     /* load y[j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4     /* add */
    vmovupd %ymm4, (%r8,%r10,8)     /* store */
    addq    $4, %r10
    jmp     .Lvec_update

.Lscal_update:
    cmpq    %rsi, %r10
    jge     .Lupdate_done
    vmovsd  (%rdx,%r10,8), %xmm3    /* A[i][j] */
    vmulsd  %xmm2, %xmm3, %xmm3     /* * s (xmm2 is low 128 of ymm2) */
    vaddsd  (%r8,%r10,8), %xmm3, %xmm3 /* + y[j] */
    vmovsd  %xmm3, (%r8,%r10,8)     /* store */
    incq    %r10
    jmp     .Lscal_update

.Lupdate_done:
    /* Advance to next row */
    addq    %rax, %rdx              /* A += row_stride */
    addq    $8, %r9                 /* tmp += 8 */
    decq    %rdi                    /* m-- */
    jnz     .Lrow_loop

    vzeroupper
    ret

.size atax, .-atax
