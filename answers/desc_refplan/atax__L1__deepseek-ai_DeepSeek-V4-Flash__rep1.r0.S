.globl atax
.type atax, @function

atax:
    # System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    # All registers are caller-saved; no stack needed.

    # Clear y vectorized (4 doubles at a time) and scalar tail
    movq    %rsi, %r11          # r11 = n
    andq    $-4, %r11           # r11 = n & ~3 (multiple of 4)
    xorl    %r10d, %r10d        # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # zero vector for clearing y
clear_y_vec:
    cmpq    %r11, %r10
    jge     clear_y_scalar_prep
    vmovupd %ymm0, (%r8,%r10,8) # store 4 zeros
    addq    $4, %r10
    jmp     clear_y_vec

clear_y_scalar_prep:
    movq    %rsi, %r10          # j = n (we'll go backward)
    jmp     clear_y_scalar_test
clear_y_scalar:
    vmovsd  %xmm0, (%r8,%r10,8) # store 1 zero
    incq    %r10
clear_y_scalar_test:
    cmpq    %r11, %r10
    jl      clear_y_scalar      # while j < n

    # Main row loop: rdi = m, rdx points to current row
    # r9 points to tmp[i]
row_loop:
    testq   %rdi, %rdi
    jle     done               # if m <= 0 (shouldn't happen, but safe)

    # --- dot product: tmp[i] = sum_j A[i][j] * x[j] ---
    xorl    %r10d, %r10d       # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator (4 lanes)
dot_vec:
    cmpq    %r11, %r10
    jge     dot_vec_end
    vmovupd (%rdx,%r10,8), %ymm1   # load A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm2   # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1    # A*x
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    addq    $4, %r10
    jmp     dot_vec

dot_vec_end:
    # Reduce ymm0 to scalar sum
    vextractf128 $1, %ymm0, %xmm1   # upper 128 -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # combine lower+upper
    vpermilpd $1, %xmm0, %xmm1     # swap lanes
    vaddsd  %xmm1, %xmm0, %xmm0    # sum both doubles -> scalar in low lane
    # scalar tail
    movq    %r11, %r10             # j = n_vec
    vxorpd  %xmm2, %xmm2, %xmm2    # scalar accumulator (use xmm2)
dot_scalar:
    cmpq    %rsi, %r10
    jge     dot_scalar_end
    vmovsd  (%rdx,%r10,8), %xmm3   # load A[i][j]
    vmulsd  (%rcx,%r10,8), %xmm3, %xmm3  # multiply by x[j]
    vaddsd  %xmm3, %xmm2, %xmm2    # accumulate
    incq    %r10
    jmp     dot_scalar

dot_scalar_end:
    # combine vector and scalar sums
    vaddsd  %xmm2, %xmm0, %xmm0    # final scalar sum
    vmovsd  %xmm0, (%r9)           # tmp[i] = s

    # --- update y[j] += A[i][j] * s for all j ---
    xorl    %r10d, %r10d           # j = 0
    vbroadcastsd (%r9), %ymm4      # broadcast s (4 copies)
y_vec:
    cmpq    %r11, %r10
    jge     y_vec_end
    vmovupd (%rdx,%r10,8), %ymm1   # load A[i][j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1    # A * s
    vmovupd (%r8,%r10,8), %ymm2    # load y[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2    # y + A*s
    vmovupd %ymm2, (%r8,%r10,8)    # store back
    addq    $4, %r10
    jmp     y_vec

y_vec_end:
    # scalar tail
    movq    %r11, %r10             # j = n_vec
    vmovsd  (%r9), %xmm0           # s scalar
y_scalar:
    cmpq    %rsi, %r10
    jge     y_scalar_end
    vmovsd  (%rdx,%r10,8), %xmm1   # load A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1    # A * s
    vmovsd  (%r8,%r10,8), %xmm2    # load y[j]
    vaddsd  %xmm1, %xmm2, %xmm2    # y + A*s
    vmovsd  %xmm2, (%r8,%r10,8)    # store back
    incq    %r10
    jmp     y_scalar

y_scalar_end:
    # Move to next row
    leaq    (%rdx,%rsi,8), %rdx    # rdx += n * 8
    addq    $8, %r9                # tmp pointer++
    decq    %rdi
    jmp     row_loop

done:
    vzeroupper
    ret
.size atax, .-atax
