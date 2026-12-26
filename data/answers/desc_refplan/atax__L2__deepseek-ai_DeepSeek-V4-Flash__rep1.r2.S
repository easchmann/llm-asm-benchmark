    .text
    .globl atax

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    # Compute n & ~3 for the vector part size
    movq    %rsi, %r11
    andq    $-4, %r11           # r11 = n & ~3

    # Clear y: vector part then scalar tail
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d        # j = 0
clear_y_vector:
    cmpq    %r11, %r10
    jge     clear_y_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     clear_y_vector
clear_y_scalar:
    cmpq    %rsi, %r10
    jge     clear_y_done
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     clear_y_scalar
clear_y_done:

    # Row loop: rdi = m (already set), rdx = A, r9 = tmp
row_loop:
    testq   %rdi, %rdi
    jz      done

    # ---- Dot product: s = sum_j A[i][j] * x[j] ----
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator = 0
    xorl    %r10d, %r10d          # j = 0

dot_vector:
    cmpq    %r11, %r10
    jge     dot_scalar
    vmovupd (%rdx,%r10,8), %ymm2
    vmovupd (%rcx,%r10,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     dot_vector

dot_scalar:
    # Reduce 4 lanes to 1 scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1    # xmm1 = low128 + high128 (2 doubles)
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1    # xmm1 = total sum

    # Scalar tail for dot product (j from current r10 to n)
    cmpq    %rsi, %r10
    jge     dot_done
dot_scalar_loop:
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r10
    cmpq    %rsi, %r10
    jl      dot_scalar_loop
dot_done:
    # Store s to tmp[i]
    vmovsd  %xmm1, (%r9)

    # ---- Update y[j] += A[i][j] * s for all j ----
    vbroadcastsd (%r9), %ymm4      # ymm4 = s broadcast
    xorl    %r10d, %r10d           # j = 0

update_vector:
    cmpq    %r11, %r10
    jge     update_scalar
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd (%r8,%r10,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     update_vector

update_scalar:
    cmpq    %rsi, %r10
    jge     update_done
update_scalar_loop:
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2    # s * A[i][j]
    vmovsd  (%r8,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      update_scalar_loop
update_done:

    # Advance A to next row and tmp to next element
    leaq    (%rdx,%rsi,8), %rdx    # rdx += 8*n
    addq    $8, %r9                # tmp++
    decq    %rdi
    jmp     row_loop

done:
    vzeroupper
    ret
