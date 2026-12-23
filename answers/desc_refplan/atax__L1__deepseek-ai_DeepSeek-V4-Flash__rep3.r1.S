.globl atax
    .text

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # Compute r11 = n & -4 (multiple of 4 for vector loops)
    movq %rsi, %r11
    andq $-4, %r11

    # ---- Clear y ----
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0
    xorl %r10d, %r10d            # j = 0
clear_vec:
    cmpq %r11, %r10
    jge clear_scalar
    vmovupd %ymm0, (%r8,%r10,8)  # clear 4 doubles at y[j]
    addq $4, %r10
    jmp clear_vec
clear_scalar:
    cmpq %rsi, %r10
    jge clear_done
    vmovsd %xmm0, (%r8,%r10,8)   # clear 1 double
    incq %r10
    jmp clear_scalar
clear_done:

    # ---- Begin row loop ----
    # rdi = m (remaining rows)
    # rdx = pointer to current row
    # r9 = pointer to tmp[i]
row_loop:
    testq %rdi, %rdi
    jle finish

    # ---- Dot product: tmp[i] = sum_j A[i][j]*x[j] ----
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator = 0
    xorl %r10d, %r10d            # j = 0
dot_vec:
    cmpq %r11, %r10
    jge dot_scalar
    vmovupd (%rdx,%r10,8), %ymm2  # load A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3  # load x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm2    # A*x
    vaddpd %ymm2, %ymm1, %ymm1    # sum
    addq $4, %r10
    jmp dot_vec
dot_scalar:
    # horizontal add of ymm1 (4 doubles)
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm2   # high lane
    vaddpd %ymm2, %ymm1, %ymm1    # sum first two lanes
    vhaddpd %ymm1, %ymm1, %ymm1  # sum within lanes
    # now ymm1[0] = dot product (lower 64 bits)
    # scalar tail:
    cmpq %r10, %rsi
    jle store_dot
scalar_dot:
    vmovsd (%rdx,%r10,8), %xmm2   # A[i][j]
    vmulsd (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %r10
    cmpq %rsi, %r10
    jl scalar_dot
store_dot:
    vmovsd %xmm1, (%r9)           # tmp[i] = s (only lower 64 bits used)

    # ---- Update y: y[j] += A[i][j]*s ----
    vbroadcastsd %xmm1, %ymm1     # ymm1 = s,s,s,s
    xorl %r10d, %r10d             # j=0
y_vec:
    cmpq %r11, %r10
    jge y_scalar
    vmovupd (%rdx,%r10,8), %ymm2   # load A[i][j..j+3]
    vmovupd (%r8,%r10,8), %ymm3    # load y[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2    # A*s
    vaddpd %ymm2, %ymm3, %ymm3    # y + A*s
    vmovupd %ymm3, (%r8,%r10,8)
    addq $4, %r10
    jmp y_vec
y_scalar:
    cmpq %rsi, %r10
    jge next_row
scalar_y:
    vmovsd (%rdx,%r10,8), %xmm2   # A[i][j]
    vmulsd %xmm1, %xmm2, %xmm2    # A*s
    vaddsd (%r8,%r10,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%r10,8)
    incq %r10
    cmpq %rsi, %r10
    jl scalar_y

next_row:
    # advance pointers
    leaq (%rdx,%rsi,8), %rdx      # rdx += n*8
    addq $8, %r9                  # r9 += 8 (tmp pointer)
    decq %rdi
    jmp row_loop

finish:
    vzeroupper
    ret
