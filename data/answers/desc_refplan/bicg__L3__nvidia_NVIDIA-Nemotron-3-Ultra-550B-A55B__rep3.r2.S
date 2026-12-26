/* bicg.S - BLAS-like kernel: s = A^T * r; q = A * p */
/* System V AMD64 ABI, GNU assembler, AT&T syntax */

.section .text
.align 16
.globl bicg
.type bicg, @function

bicg:
    /* Arguments:
       rdi = m (columns of A, length of s and p)
       rsi = n (rows of A, length of q and r)
       rdx = A (n x m matrix, row-major)
       rcx = s (output, length m)
       r8  = q (output, length n)
       r9  = p (input, length m)
       7th argument r (input, length n) at 8(%rsp)
    */

    /* Load 7th argument r into r10 */
    mov     8(%rsp), %r10

    /* r11 = m & -4 (largest multiple of 4 <= m) */
    mov     %rdi, %r11
    and     $-4, %r11

    /* ------------------------------------------------------------------ *
     * 1. Clear s (vector part then scalar part)                          *
     * ------------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    xor     %rax, %rax                    # j = 0
    test    %r11, %r11
    jz      .Lclear_s_scalar
.Lclear_s_vector:
    vmovupd %ymm0, (%rcx,%rax,8)         # store 4 zeros
    add     $4, %rax
    cmp     %r11, %rax
    jl      .Lclear_s_vector
.Lclear_s_scalar:
    cmp     %rdi, %rax
    jge     .Lclear_s_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lclear_s_scalar
.Lclear_s_done:

    /* ------------------------------------------------------------------ *
     * 2. Main loop over rows i = 0 .. n-1                                *
     * ------------------------------------------------------------------ */
    test    %rsi, %rsi
    jz      .Ldone_rows

.Lrow_loop:
    /* Clear accumulator for q[i] */
    vxorpd  %ymm2, %ymm2, %ymm2          # ymm2 = 0

    /* Load r[i] into xmm6 and broadcast to ymm3 */
    movsd   (%r10), %xmm6                # xmm6 = r[i]
    vbroadcastsd %xmm6, %ymm3            # ymm3 = [r[i], r[i], r[i], r[i]]

    /* Vector part: j = 0 .. r11-1 step 4 */
    xor     %rax, %rax                    # j = 0
    test    %r11, %r11
    jz      .Lscalar_part

.Lvector_loop:
    /* Load A[i, j..j+3] */
    vmovupd (%rdx,%rax,8), %ymm4         # ymm4 = A[i, j:j+3]

    /* ymm2 += A[i, j:j+3] * p[j:j+3] */
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5   # ymm5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2          # ymm2 += ymm5

    /* s[j:j+3] += A[i, j:j+3] * r[i] */
    vmulpd  %ymm3, %ymm4, %ymm5          # ymm5 = A * r[i]
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5  # ymm5 += s[j:j+3]
    vmovupd %ymm5, (%rcx,%rax,8)         # store back

    add     $4, %rax
    cmp     %r11, %rax
    jl      .Lvector_loop

.Lscalar_part:
    /* Horizontal reduction of ymm2 -> xmm0 (sum of 4 lanes) */
    vextractf128 $1, %ymm2, %xmm1        # high 128 bits
    vaddpd  %xmm1, %xmm2, %xmm2          # add low and high
    vhaddpd %xmm2, %xmm2, %xmm2          # horizontal add
    movsd   %xmm2, %xmm0                 # xmm0 = scalar sum

    /* Scalar tail: j = r11 .. m-1 */
    cmp     %rdi, %rax
    jge     .Lstore_q

.Lscalar_loop:
    movsd   (%rdx,%rax,8), %xmm1         # Aij
    movsd   (%r9,%rax,8), %xmm5          # p[j]
    vmulsd  %xmm1, %xmm5, %xmm2          # Aij * p[j]
    vaddsd  %xmm2, %xmm0, %xmm0          # accumulate q[i]

    vmulsd  %xmm6, %xmm1, %xmm2          # Aij * r[i]  (using xmm6)
    movsd   (%rcx,%rax,8), %xmm5         # load s[j]
    vaddsd  %xmm2, %xmm5, %xmm5          # s[j] += ...
    movsd   %xmm5, (%rcx,%rax,8)         # store s[j]

    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop

.Lstore_q:
    movsd   %xmm0, (%r8)                 # q[i] = sum

    /* Advance to next row */
    lea     (%rdx,%rdi,8), %rdx          # A += m * sizeof(double)
    add     $8, %r10                     # r += 1
    add     $8, %r8                      # q += 1

    dec     %rsi
    jnz     .Lrow_loop

.Ldone_rows:
    vzeroupper
    ret

.size bicg, .-bicg
