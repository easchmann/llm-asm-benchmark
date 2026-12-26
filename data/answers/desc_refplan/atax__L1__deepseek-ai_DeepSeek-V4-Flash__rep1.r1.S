.globl atax
.type atax, @function

atax:
    # System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    # No stack usage needed

    # --- Clear y: first 4 doubles at a time, then scalar tail ---
    movq    %rsi, %r11          # r11 = n
    andq    $-4, %r11           # r11 = n & ~3 (multiple of 4)
    xorl    %r10d, %r10d        # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # zero vector
clear_y_vec:
    cmpq    %r11, %r10
    jge     clear_y_scalar_prep
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     clear_y_vec

clear_y_scalar_prep:
    movq    %r11, %r10          # j = n_vec
clear_y_scalar:
    cmpq    %rsi, %r10
    jge     row_loop_prep
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     clear_y_scalar

row_loop_prep:
    testq   %rdi, %rdi
    jle     done                # m==0 (shouldn't happen)

row_loop:
    # --- Dot product: tmp[i] = sum A[i][j]*x[j] ---
    xorl    %r10d, %r10d        # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator
dot_vec:
    cmpq    %r11, %r10
    jge     dot_vec_end
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     dot_vec

dot_vec_end:
    # Reduce ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Scalar tail for dot product
    movq    %r11, %r10
    vxorpd  %xmm2, %xmm2, %xmm2   # scalar accumulator
dot_scalar:
    cmpq    %rsi, %r10
    jge     dot_scalar_end
    vmovsd  (%rdx,%r10,8), %xmm3
    vmulsd  (%rcx,%r10,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r10
    jmp     dot_scalar

dot_scalar_end:
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)           # tmp[i] = s

    # --- Update y[j] += A[i][j]*s ---
    xorl    %r10d, %r10d
    vbroadcastsd (%r9), %ymm4
y_vec:
    cmpq    %r11, %r10
    jge     y_vec_end
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     y_vec

y_vec_end:
    movq    %r11, %r10
    vmovsd  (%r9), %xmm0
y_scalar:
    cmpq    %rsi, %r10
    jge     y_scalar_end
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r8,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     y_scalar

y_scalar_end:
    # Next row
    leaq    (%rdx,%rsi,8), %rdx   # rdx += n*8
    addq    $8, %r9               # tmp pointer++
    decq    %rdi
    jnz     row_loop

done:
    vzeroupper
    ret
.size atax, .-atax
