.globl trmv
.type trmv, @function
trmv:
    # System V AMD64 calling convention:
    # rdi = n (long), rsi = L (const double*), rdx = x (const double*), rcx = y (double*)
    xor     %r8, %r8            # i = 0 (row index)
    lea     (,%rdi,8), %r10     # r10 = 8*n (byte stride per row)

.row_loop:
    cmp     %r8, %rdi           # i < n ?
    jge     .done

    lea     1(%r8), %r11        # r11 = i+1 (number of valid columns in this row)
    mov     %r11, %rax
    and     $-4, %rax           # rax = (i+1) rounded down to multiple of 4 (vector loop limit)

    vxorpd  %ymm0, %ymm0, %ymm0 # clear 4-lane accumulator
    xor     %r9, %r9            # j = 0 (column index)

    # Vectorized part: process 4 elements per iteration while j < rax
    test    %rax, %rax
    jz      .scalar_part
    cmp     %rax, %r9
    jge     .scalar_part

.vector_loop:
    vmovupd (%rsi,%r9,8), %ymm1     # load L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2     # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %r9
    cmp     %rax, %r9
    jl      .vector_loop

.scalar_part:
    # Horizontal reduction of ymm0 (4 partial sums) to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits (lanes 2,3) -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low (lanes 0+2, 1+3)
    vshufpd $1, %xmm0, %xmm0, %xmm1 # swap the two doubles in xmm0 -> xmm1 = [high, low]
    vaddsd  %xmm1, %xmm0, %xmm0     # add high to low -> total sum in low 64 bits of xmm0

    # Scalar cleanup: process remaining 1..3 elements (j from rax to i)
.scalar_loop:
    cmp     %r9, %r8
    ja      .store_result           # unsigned: if j > i, exit loop
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .scalar_loop

.store_result:
    vmovsd  %xmm0, (%rcx,%r8,8)   # y[i] = sum

    add     %r10, %rsi            # advance to next row (L += 8*n)
    inc     %r8
    jmp     .row_loop

.done:
    vzeroupper
    ret
.size trmv, .-trmv
