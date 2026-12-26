.text
.globl syrk
.type syrk, @function
syrk:
.cfi_startproc
    pushq   %rbx                    # save callee-saved rbx
    .cfi_def_cfa_offset 16
    .cfi_offset rbx, -16

    # Registers on entry (System V AMD64 ABI):
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

    movq    %rsi, %rbx              # rbx = m
    andq    $-4, %rbx               # rbx = m rounded down to multiple of 4 (m_rounded)

    movq    %rdx, %r9               # r9 = current row of C (starts at C)
    movq    %rcx, %r8               # r8 = current row of A (row i, starts at A)
    xorq    %rdx, %rdx              # rdx = i = 0

    # Outer loop over i (0 <= i < n)
.L_outer:
    movq    %rcx, %r10              # r10 = row j of A (starts at A for each i)
    xorq    %r11, %r11              # r11 = j = 0

    # Inner loop over j (0 <= j <= i)
.L_inner:
    # Compute dot product of A[i] and A[j] (length m)
    vxorpd  %ymm2, %ymm2, %ymm2     # clear vector accumulator (4 lanes)
    xorq    %rax, %rax              # rax = k = 0 (element index)

    # Vectorized part: k < m_rounded, step 4
.L_vector_loop:
    vmovupd (%r8,%rax,8), %ymm3     # load 4 doubles from A[i]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3  # multiply with A[j]
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $4, %rax                # k += 4
    cmpq    %rbx, %rax
    jl      .L_vector_loop

    # Reduce ymm2 (4 lanes) to a scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add -> both lanes hold sum

    # Scalar tail: k from m_rounded to m-1
.L_scalar_loop:
    cmpq    %rsi, %rax
    jge     .L_dot_done
    vmovsd  (%r8,%rax,8), %xmm3     # load A[i][k]
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3  # multiply by A[j][k]
    vaddsd  %xmm3, %xmm2, %xmm2     # accumulate into scalar dot product
    incq    %rax
    jmp     .L_scalar_loop

.L_dot_done:
    # xmm2 now holds the dot product
    # Update C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r9,%r11,8), %xmm3     # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)     # store back to C[i][j]

    # Advance to next j
    incq    %r11                    # j++
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*m (next row of A)
    cmpq    %rdx, %r11              # compare j with i
    jle     .L_inner                # loop while j <= i

    # Advance to next i
    leaq    (%r9,%rdi,8), %r9       # r9 += 8*n (next row of C)
    leaq    (%r8,%rsi,8), %r8       # r8 += 8*m (next row of A)
    incq    %rdx                    # i++
    cmpq    %rdi, %rdx              # compare i with n
    jl      .L_outer                # loop while i < n

    popq    %rbx                    # restore rbx
    .cfi_def_cfa_offset 8
    vzeroupper                      # clear upper halves of ymm registers
    ret
.cfi_endproc
.size syrk, .-syrk

