.globl trmv
.text

trmv:
    # System V: rdi = n, rsi = L, rdx = x, rcx = y
    # Use only caller-saved registers, no stack saves needed.
    xorl    %r8d, %r8d              # r8 = row index i

row_loop:
    cmpq    %rdi, %r8               # if i >= n, done
    jge     done

    # rsi points to current row (L + i*n*8) — we keep it as row pointer.
    # r9 = j, r10 = i+1, r11 = vector count (multiple of 4)
    leal    1(%r8), %r10d           # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i+1) & -4

    vxorpd  %ymm0, %ymm0, %ymm0     # zero accumulator
    xorl    %r9d, %r9d              # j = 0

vector_loop:
    cmpq    %r11, %r9
    jge     vector_done
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r9
    jmp     vector_loop

vector_done:
    # Horizontal sum of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0 contains [sum, sum] (low and high halves)

    # Extract low double from xmm0 into scalar
    vmovddup %xmm0, %xmm0           # duplicate low double into both lanes
    # Now scalar part can use xmm0[0] as sum

scalar_loop:
    cmpq    %r8, %r9                # j > i ?
    jg      scalar_done
    movsd   (%rsi,%r9,8), %xmm1     # L[i][j]
    mulsd   (%rdx,%r9,8), %xmm1     # * x[j]
    addsd   %xmm1, %xmm0            # accumulate
    incq    %r9
    jmp     scalar_loop

scalar_done:
    # Store y[i] (low double of xmm0)
    movsd   %xmm0, (%rcx,%r8,8)

    # Advance row pointer by 8*n bytes
    leaq    (%rsi,%rdi,8), %rsi

    incq    %r8                     # i++
    jmp     row_loop

done:
    vzeroupper
    ret
