.section .text
.globl trmv
.type trmv, @function

trmv:
    pushq   %rbx                    # save callee-saved register

    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %rbx
    shlq    $3, %rbx                # rbx = stride = n * 8 (bytes per row)

    xorq    %r8, %r8                # i = 0

.row_loop:
    cmpq    %rdi, %r8               # compare i with n
    jge     .done                   # if i >= n, exit

    # r10 = i + 1
    leaq    1(%r8), %r10
    # r11 = (i + 1) & -4  (largest multiple of 4 <= i+1)
    movq    %r10, %r11
    andq    $-4, %r11

    # clear vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # vectorized part: process 4 doubles per iteration
    xorq    %r9, %r9                # j = 0
    testq   %r11, %r11
    jz      .vector_done

.vector_loop:
    # load 4 elements from L[row + j]
    vmovupd (%rsi, %r9, 8), %ymm1
    # load 4 elements from x[j]
    vmovupd (%rdx, %r9, 8), %ymm2
    # multiply
    vmulpd  %ymm1, %ymm2, %ymm1
    # accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9                 # j += 4
    cmpq    %r11, %r9
    jl      .vector_loop

.vector_done:
    # reduce ymm0 (4 partial sums) to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[63:0] = sum of 4 lanes

    # scalar part: j from r11 to i (inclusive)
    # r9 already equals r11 (or 0 if vector loop skipped)
    cmpq    %r8, %r9
    jg      .scalar_done

.scalar_loop:
    # load L[row + j] and x[j]
    vmovsd  (%rsi, %r9, 8), %xmm1
    vmovsd  (%rdx, %r9, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r9
    cmpq    %r8, %r9
    jle     .scalar_loop

.scalar_done:
    # store result to y[i]
    vmovsd  %xmm0, (%rcx, %r8, 8)

    # advance to next row
    addq    %rbx, %rsi              # rsi += stride
    incq    %r8                     # i++
    jmp     .row_loop

.done:
    vzeroupper
    popq    %rbx
    ret

.size trmv, .-trmv
