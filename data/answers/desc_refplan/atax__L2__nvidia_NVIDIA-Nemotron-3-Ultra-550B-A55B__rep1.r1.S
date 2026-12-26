.section .text
.globl atax
.type atax, @function
atax:
    /* Arguments (System V AMD64):
     *   rdi = m (rows)
     *   rsi = n (cols)
     *   rdx = A (m x n matrix, row-major)
     *   rcx = x (vector length n)
     *   r8  = y (output vector length n, initially undefined)
     *   r9  = tmp (scratch space length m)
     */

    /* Compute n rounded down to a multiple of 4 */
    mov     %rsi, %r11
    and     $-4, %r11

    /* Clear y to zero */
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 0
    xor     %r10, %r10                # j = 0

clear_y_vec:
    cmp     %r11, %r10
    jge     clear_y_scalar
    vmovupd %ymm0, (%r8,%r10,8)       # store 4 zeros
    add     $4, %r10
    jmp     clear_y_vec

clear_y_scalar:
    cmp     %rsi, %r10
    jge     row_loop
    vmovq   %xmm0, (%r8,%r10,8)       # store 1 zero
    inc     %r10
    jmp     clear_y_scalar

/* Main loop over rows */
row_loop:
    test    %rdi, %rdi
    jz      end_function

    /* Dot product: s = sum_j A[i][j] * x[j] */
    vxorpd  %ymm1, %ymm1, %ymm1       # vector partial sums = 0
    vxorpd  %xmm5, %xmm5, %xmm5       # scalar tail sum = 0
    xor     %r10, %r10                # j = 0

dot_vec:
    cmp     %r11, %r10
    jge     dot_scalar
    vmovupd (%rdx,%r10,8), %ymm2      # load 4 elements of A
    vmovupd (%rcx,%r10,8), %ymm3      # load 4 elements of x
    vmulpd  %ymm3, %ymm2, %ymm2       # multiply
    vaddpd  %ymm2, %ymm1, %ymm1       # accumulate in vector register
    add     $4, %r10
    jmp     dot_vec

dot_scalar:
    cmp     %rsi, %r10
    jge     dot_done
    vmovsd  (%rdx,%r10,8), %xmm2      # load one element of A
    vmovsd  (%rcx,%r10,8), %xmm3      # load one element of x
    vmulsd  %xmm3, %xmm2, %xmm2       # multiply
    vaddsd  %xmm2, %xmm5, %xmm5       # accumulate in scalar register
    inc     %r10
    jmp     dot_scalar

dot_done:
    /* Horizontal sum of the four lanes in ymm1 */
    vextractf128 $1, %ymm1, %xmm2     # upper two lanes
    vaddpd  %xmm2, %xmm1, %xmm1       # add upper to lower
    vhaddpd %xmm1, %xmm1, %xmm1       # sum the two remaining lanes
    /* Now xmm1[0] holds the vector sum. Add the scalar tail. */
    vaddsd  %xmm5, %xmm1, %xmm1       # total dot product
    vmovsd  %xmm1, (%r9)              # store s to tmp[i]

    /* Broadcast s to all four lanes of ymm4 */
    vbroadcastsd (%r9), %ymm4

    /* Update y: y[j] += A[i][j] * s */
    xor     %r10, %r10                # j = 0

update_vec:
    cmp     %r11, %r10
    jge     update_scalar
    vmovupd (%rdx,%r10,8), %ymm2      # load 4 elements of A
    vmulpd  %ymm4, %ymm2, %ymm2       # multiply by s
    vmovupd (%r8,%r10,8), %ymm3       # load 4 elements of y
    vaddpd  %ymm2, %ymm3, %ymm3       # add
    vmovupd %ymm3, (%r8,%r10,8)       # store back
    add     $4, %r10
    jmp     update_vec

update_scalar:
    cmp     %rsi, %r10
    jge     update_done
    vmovsd  (%rdx,%r10,8), %xmm2      # load one element of A
    vmulsd  %xmm4, %xmm2, %xmm2       # multiply by s (xmm4 = low half of ymm4)
    vaddsd  (%r8,%r10,8), %xmm2, %xmm3 # add to y[j]
    vmovsd  %xmm3, (%r8,%r10,8)       # store back
    inc     %r10
    jmp     update_scalar

update_done:
    /* Advance to next row */
    lea     (%rdx,%rsi,8), %rdx       # rdx += 8 * n
    add     $8, %r9                   # tmp += 8
    dec     %rdi
    jnz     row_loop

end_function:
    vzeroupper
    ret
.size atax, .-atax
