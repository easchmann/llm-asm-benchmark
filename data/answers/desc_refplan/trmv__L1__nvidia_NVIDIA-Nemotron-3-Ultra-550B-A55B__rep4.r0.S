.section .text
.globl trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r8  = row index i
    # r9  = column index j
    # r10 = row stride (8*n)
    # r11 = vector loop limit (multiple of 4 <= i+1)
    # ymm0 = vector accumulator
    # ymm1 = temporary for vector multiply
    # xmm0 = scalar accumulator (after reduction)
    # xmm1 = temporary for scalar multiply

    xor     %r8, %r8            # i = 0
    mov     %rdi, %r10          # r10 = n
    shl     $3, %r10            # r10 = 8*n (row stride in bytes)

.row_loop:
    # compute vector_limit = (i+1) & -4
    lea     1(%r8), %r11
    and     $-4, %r11           # r11 = (i+1) rounded down to multiple of 4

    vxorpd  %ymm0, %ymm0, %ymm0 # clear vector accumulator

    xor     %r9, %r9            # j = 0
.vector_loop:
    cmp     %r11, %r9
    jge     .vector_done
    vmovupd (%rsi,%r9,8), %ymm1          # load 4 doubles from L row
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1   # multiply by 4 doubles from x
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate
    add     $4, %r9
    jmp     .vector_loop
.vector_done:

    # reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of all 4 lanes

    # scalar loop for remaining columns (j from vector_limit to i)
    mov     %r11, %r9
.scalar_loop:
    cmp     %r8, %r9
    jg      .scalar_done
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r9
    jmp     .scalar_loop
.scalar_done:

    # store y[i]
    movsd   %xmm0, (%rcx,%r8,8)

    # advance to next row
    add     %r10, %rsi          # rsi += 8*n
    inc     %r8
    cmp     %rdi, %r8
    jl      .row_loop

    vzeroupper
    ret
.size trmv, .-trmv
