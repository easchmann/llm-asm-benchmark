.section .text
.globl trmv
.type trmv, @function

trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */
    xor     %r8, %r8                # i = 0
    test    %rdi, %rdi
    jle     .Lend                   # n >= 1 per spec, but be safe

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # clear vector accumulator

    mov     %r8, %r10               # r10 = i
    inc     %r10                    # r10 = i + 1
    mov     %r10, %r11
    and     $-4, %r11               # r11 = (i + 1) & -4  (largest multiple of 4 <= i+1)

    xor     %r9, %r9                # j = 0
    cmp     $0, %r11
    je      .Lscalar_start          # skip vector loop if r11 == 0

.Lvector_loop:
    vmovupd (%rsi, %r9, 8), %ymm1   # load 4 doubles from L[row + j]
    vmovupd (%rdx, %r9, 8), %ymm2   # load 4 doubles from x[j]
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = L * x
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %r9                 # j += 4
    cmp     %r11, %r9
    jl      .Lvector_loop

.Lscalar_start:
    /* Reduce ymm0 (4 partial sums) to a scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of 4 lanes

    /* Scalar loop for remaining columns j = r11 .. i */
    cmp     %r8, %r9
    jg      .Lstore                 # no scalar iterations if r11 > i

.Lscalar_loop:
    vmovsd  (%rsi, %r9, 8), %xmm1   # L[row + j]
    vmovsd  (%rdx, %r9, 8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1            # xmm1 = L * x
    addsd   %xmm1, %xmm0            # accumulate
    inc     %r9
    cmp     %r8, %r9
    jle     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx, %r8, 8)   # y[i] = sum

    /* Advance to next row: rsi += 8 * n */
    lea     (%rsi, %rdi, 8), %rsi
    inc     %r8                     # i++
    cmp     %rdi, %r8
    jl      .Lrow_loop

.Lend:
    vzeroupper
    ret

.size trmv, .-trmv
