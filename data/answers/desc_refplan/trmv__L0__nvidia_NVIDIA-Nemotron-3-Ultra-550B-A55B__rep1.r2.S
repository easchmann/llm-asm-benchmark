.text
.globl trmv
.type trmv, @function
.align 16

trmv:
    /* %rdi = n, %rsi = L, %rdx = x, %rcx = y */
    /* Compute stride = 8*n */
    leaq    (,%rdi,8), %rax           # %rax = 8*n (row stride in bytes)
    xorq    %r8, %r8                  # %r8 = i = 0

.row_loop:
    cmpq    %r8, %rdi                 # if i >= n, exit
    jge     .done

    /* %r10 = i + 1 */
    leaq    1(%r8), %r10
    /* %r11 = %r10 & -4 (largest multiple of 4 <= i+1) */
    movq    %r10, %r11
    andq    $-4, %r11

    /* Clear vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vectorized part: j = 0; j < %r11; j += 4 */
    xorq    %r9, %r9                  # %r9 = j = 0
    testq   %r11, %r11
    jz      .scalar_loop              # skip if %r11 == 0

.vec_loop:
    /* Load 4 doubles from L[row + 8*j] */
    vmovupd (%rsi,%r9,8), %ymm1
    /* Load 4 doubles from x[8*j] */
    vmovupd (%rdx,%r9,8), %ymm2
    /* Multiply and accumulate */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    cmpq    %r9, %r11
    jl      .vec_loop

    /* Horizontal reduction of %ymm0 to scalar in %xmm0 */
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add low and high halves
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add within 128-bit
    /* Now %xmm0[0] = sum of all 4 lanes, %xmm0[1] = same */

.scalar_loop:
    /* Scalar part: j from %r11 to %r8 (inclusive) */
    movq    %r11, %r9                 # j = %r11
    cmpq    %r9, %r8
    jl      .store_result             # if %r11 > i, no scalar iterations

.scalar_iter:
    /* Load L[i*n + j] and x[j] */
    movsd   (%rsi,%r9,8), %xmm1
    movsd   (%rdx,%r9,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %r9, %r8
    jle     .scalar_iter

.store_result:
    /* Store y[i] = sum */
    movsd   %xmm0, (%rcx,%r8,8)

    /* Advance to next row */
    addq    %rax, %rsi                # %rsi += 8*n
    incq    %r8                       # i++
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv
