.section .text
.globl trmv
.type trmv, @function
.p2align 4
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Compute row stride = 8 * n
    movq    %rdi, %r10
    shlq    $3, %r10            # r10 = 8 * n (bytes per row)

    xorq    %r8, %r8            # i = 0

.loop_row:
    cmpq    %rdi, %r8
    jge     .done

    # Number of used elements in this row: i+1
    leaq    1(%r8), %r11        # r11 = i + 1
    movq    %r11, %r9
    andq    $-4, %r9            # r9 = (i+1) rounded down to multiple of 4

    # Vector accumulation (4 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0 # clear accumulator
    xorq    %rax, %rax          # j = 0

.vector_loop:
    cmpq    %r9, %rax
    jge     .vector_done

    vmovupd (%rsi,%rax,8), %ymm1              # load L[i][j..j+3]
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1       # multiply by x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0               # accumulate

    addq    $4, %rax
    jmp     .vector_loop

.vector_done:
    # Horizontal reduction of ymm0 to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add upper to lower
    vhaddpd %xmm0, %xmm0, %xmm0     # pairwise add
    vhaddpd %xmm0, %xmm0, %xmm0     # final sum in xmm0[0]

    # Scalar remainder loop: j from rounded to i
    movq    %r9, %rax                         # j = rounded

.scalar_loop:
    cmpq    %r8, %rax
    jg      .scalar_done

    vmovsd  (%rsi,%rax,8), %xmm1              # load L[i][j]
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1       # multiply by x[j]
    vaddsd  %xmm1, %xmm0, %xmm0               # accumulate

    incq    %rax
    jmp     .scalar_loop

.scalar_done:
    vmovsd  %xmm0, (%rcx,%r8,8)               # store y[i]

    incq    %r8                               # next row
    addq    %r10, %rsi                        # advance row pointer by 8*n bytes
    jmp     .loop_row

.done:
    vzeroupper
    ret

.size trmv, .-trmv
