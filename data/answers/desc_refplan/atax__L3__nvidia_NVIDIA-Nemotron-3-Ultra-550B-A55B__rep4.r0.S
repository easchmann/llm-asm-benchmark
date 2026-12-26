.section .text
.globl atax
.type atax, @function
atax:
    /* Arguments:
       rdi = m
       rsi = n
       rdx = A
       rcx = x
       r8  = y
       r9  = tmp
    */

    /* r11 = n rounded down to multiple of 4 */
    mov     r11, rsi
    and     r11, -4

    /* rax = row stride in bytes = 8 * n */
    lea     rax, [rsi*8]

    /* Clear y (vector part) */
    vxorpd  ymm0, ymm0, ymm0        /* zero vector */
    xor     r10, r10                /* j = 0 */
.Lclear_vec:
    cmp     r10, r11
    jge     .Lclear_scal
    vmovupd [r8 + 8*r10], ymm0
    add     r10, 4
    jmp     .Lclear_vec

.Lclear_scal:
    cmp     r10, rsi
    jge     .Lclear_done
    vmovsd  [r8 + 8*r10], xmm0
    inc     r10
    jmp     .Lclear_scal

.Lclear_done:

    /* Main loop over rows */
.Lrow_loop:
    /* Dot product: s = A[i] • x */
    vxorpd  ymm1, ymm1, ymm1        /* accumulator = 0 */
    xor     r10, r10                /* j = 0 */

.Lvec_dot:
    cmp     r10, r11
    jge     .Lreduce_dot
    vmovupd ymm2, [rdx + 8*r10]     /* load 4 elements of A[i] */
    vmovupd ymm3, [rcx + 8*r10]     /* load 4 elements of x */
    vmulpd  ymm2, ymm2, ymm3        /* multiply */
    vaddpd  ymm1, ymm1, ymm2        /* accumulate */
    add     r10, 4
    jmp     .Lvec_dot

.Lreduce_dot:
    /* Reduce 4 lanes of ymm1 to a scalar in xmm1 */
    vextractf128 xmm2, ymm1, 1      /* upper 128 bits */
    vaddpd  xmm1, xmm1, xmm2        /* add upper to lower */
    vhaddpd xmm1, xmm1, xmm1        /* horizontal add: xmm1[0] = total sum */

.Lscal_dot:
    cmp     r10, rsi
    jge     .Ldot_done
    vmovsd  xmm2, [rdx + 8*r10]     /* A[i][j] */
    vmulsd  xmm2, xmm2, [rcx + 8*r10] /* * x[j] */
    vaddsd  xmm1, xmm1, xmm2        /* accumulate */
    inc     r10
    jmp     .Lscal_dot

.Ldot_done:
    vmovsd  [r9], xmm1              /* tmp[i] = s */

    /* Update y: y += A[i] * s */
    vbroadcastsd ymm2, [r9]         /* broadcast s to 4 lanes */
    xor     r10, r10                /* j = 0 */

.Lvec_update:
    cmp     r10, r11
    jge     .Lscal_update
    vmovupd ymm3, [rdx + 8*r10]     /* load A[i][j..j+3] */
    vmulpd  ymm3, ymm3, ymm2        /* multiply by s */
    vmovupd ymm4, [r8 + 8*r10]      /* load y[j..j+3] */
    vaddpd  ymm4, ymm4, ymm3        /* add */
    vmovupd [r8 + 8*r10], ymm4      /* store */
    add     r10, 4
    jmp     .Lvec_update

.Lscal_update:
    cmp     r10, rsi
    jge     .Lupdate_done
    vmovsd  xmm3, [rdx + 8*r10]     /* A[i][j] */
    vmulsd  xmm3, xmm3, xmm2        /* * s (xmm2 is low 128 of ymm2) */
    vaddsd  xmm3, xmm3, [r8 + 8*r10] /* + y[j] */
    vmovsd  [r8 + 8*r10], xmm3      /* store */
    inc     r10
    jmp     .Lscal_update

.Lupdate_done:
    /* Advance to next row */
    add     rdx, rax                /* A += row_stride */
    add     r9, 8                   /* tmp += 8 */
    dec     rdi                     /* m-- */
    jnz     .Lrow_loop

    vzeroupper
    ret

.size atax, .-atax
