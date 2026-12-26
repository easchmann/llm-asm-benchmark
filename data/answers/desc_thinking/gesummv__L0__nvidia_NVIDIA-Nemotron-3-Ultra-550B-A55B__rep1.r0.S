.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq   %r12                # save callee-saved register

    movq    %rdi, %r10          # r10 = n
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta
    xorq    %r11, %r11          # r11 = i = 0
    xorq    %r12, %r12          # r12 = row_offset = 0

outer_loop:
    vxorpd  %ymm2, %ymm2, %ymm2 # tmp accumulator (A*x)
    vxorpd  %ymm3, %ymm3, %ymm3 # y accumulator (B*x)
    vxorpd  %xmm6, %xmm6, %xmm6 # scalar remainder for tmp
    vxorpd  %xmm7, %xmm7, %xmm7 # scalar remainder for y

    xorq    %rax, %rax          # rax = j = 0
    cmpq    %rax, %r10
    jge     remainder_loop      # if n == 0 (not possible per spec, but safe)

vector_loop:
    vmovupd (%rsi,%r12,%rax,8), %ymm4   # load 4 doubles from A[i][j]
    vmovupd (%r8,%rax,8), %ymm5         # load 4 doubles from x[j]
    vmulpd  %ymm5, %ymm4, %ymm4         # ymm4 = A * x
    vaddpd  %ymm4, %ymm2, %ymm2         # tmp_acc += A*x
    vmovupd (%rdx,%r12,%rax,8), %ymm4   # load 4 doubles from B[i][j]
    vmulpd  %ymm5, %ymm4, %ymm4         # ymm4 = B * x
    vaddpd  %ymm4, %ymm3, %ymm3         # y_acc += B*x
    addq    $4, %rax
    cmpq    %rax, %r10
    jl      vector_loop

remainder_loop:
    cmpq    %rax, %r10
    jge     horizontal_sum
    vmovsd  (%rsi,%r12,%rax,8), %xmm4   # scalar A[i][j]
    vmovsd  (%r8,%rax,8), %xmm5         # scalar x[j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6         # tmp_rem += A*x
    vmovsd  (%rdx,%r12,%rax,8), %xmm4   # scalar B[i][j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7         # y_rem += B*x
    incq    %rax
    jmp     remainder_loop

horizontal_sum:
    # Reduce ymm2 (tmp vector sum) to scalar in xmm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2         # add scalar remainder

    # Reduce ymm3 (y vector sum) to scalar in xmm3
    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3         # add scalar remainder

    # y[i] = alpha * tmp[i] + beta * y[i]
    vmovsd  %xmm2, %xmm8                # save tmp[i]
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3         # beta * y[i]
    vaddsd  %xmm2, %xmm3, %xmm3         # y[i] = alpha*tmp[i] + beta*y[i]

    # Store results
    vmovsd  %xmm8, (%rcx,%r11,8)        # tmp[i]
    vmovsd  %xmm3, (%r9,%r11,8)         # y[i]

    # Next row
    incq    %r11
    leaq    (%r12,%r10,8), %r12         # row_offset += n*8
    cmpq    %r11, %r10
    jl      outer_loop

    vzeroupper
    popq    %r12
    ret
