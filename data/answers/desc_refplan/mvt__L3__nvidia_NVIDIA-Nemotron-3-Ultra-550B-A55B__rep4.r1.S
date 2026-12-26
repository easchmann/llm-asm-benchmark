.section .text
.globl mvt
.type mvt, @function
mvt:
    /* Arguments:
     *   rdi = n
     *   rsi = x1
     *   rdx = x2
     *   rcx = y_1
     *   r8  = y_2
     *   r9  = A (row-major, leading dimension n)
     * Registers used:
     *   r10 = row index i
     *   r11 = column index j
     *   rax = n_vec = n & -4 (vector loop limit)
     *   ymm2 = accumulator for x1[i] (4 partial sums)
     *   ymm3 = broadcast of y_2[i]
     *   ymm4, ymm5 = temporaries
     *   xmm2 = scalar sum for x1[i] after reduction
     *   xmm3 = scalar y_2[i] for tail loop
     */

    mov     %rdi, %rax            # rax = n
    and     $~3, %rax             # rax = n_vec (largest multiple of 4 <= n)
    xor     %r10, %r10            # i = 0

.Louter:
    cmp     %r10, %rdi            # if (i >= n) exit
    jge     .Lend

    vxorpd  %ymm2, %ymm2, %ymm2   # clear x1 accumulator
    vbroadcastsd (%r8, %r10, 8), %ymm3   # ymm3 = broadcast(y_2[i])
    xor     %r11, %r11            # j = 0

    test    %rax, %rax            # if n_vec == 0 skip vector loop
    jz      .Lscalar

.Lvec_loop:
    cmp     %r11, %rax            # if (j >= n_vec) goto scalar tail
    jge     .Lscalar

    vmovupd (%r9, %r11, 8), %ymm4         # load A[i, j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5        # load y_1[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5           # ymm5 = A * y_1
    vaddpd  %ymm5, %ymm2, %ymm2           # accumulate into x1[i]

    vmulpd  %ymm3, %ymm4, %ymm5           # ymm5 = A * y_2[i]
    vaddpd  (%rdx, %r11, 8), %ymm5, %ymm5 # ymm5 += x2[j..j+3]
    vmovupd %ymm5, (%rdx, %r11, 8)        # store x2[j..j+3]

    add     $4, %r11
    jmp     .Lvec_loop

.Lscalar:
    /* Reduce ymm2 (4 partial sums) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4         # high 128 bits
    vaddpd  %xmm4, %xmm2, %xmm2           # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2           # horizontal add
    vhaddpd %xmm2, %xmm2, %xmm2           # horizontal add -> xmm2[0] = sum

    /* Extract scalar y_2[i] from ymm3 for tail loop */
    vextractf128 $0, %ymm3, %xmm3         # low 128 bits (contains y_2[i] in low 64)

.Lscalar_loop:
    cmp     %r11, %rdi            # if (j >= n) row done
    jge     .Lrow_end

    vmovsd  (%r9, %r11, 8), %xmm4         # load A[i,j]
    vmulsd  (%rcx, %r11, 8), %xmm4, %xmm4 # xmm4 *= y_1[j]
    vaddsd  %xmm4, %xmm2, %xmm2           # sum += ...

    vmovsd  (%r9, %r11, 8), %xmm4         # reload A[i,j]
    vmulsd  %xmm3, %xmm4, %xmm4           # xmm4 *= y_2[i]
    vaddsd  (%rdx, %r11, 8), %xmm4, %xmm4 # xmm4 += x2[j]
    vmovsd  %xmm4, (%rdx, %r11, 8)        # store x2[j]

    inc     %r11
    jmp     .Lscalar_loop

.Lrow_end:
    vaddsd  (%rsi, %r10, 8), %xmm2, %xmm2 # load x1[i], add sum
    vmovsd  %xmm2, (%rsi, %r10, 8)        # store x1[i]

    inc     %r10                          # i++
    lea     (%r9, %rdi, 8), %r9           # advance row pointer by 8*n bytes
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
