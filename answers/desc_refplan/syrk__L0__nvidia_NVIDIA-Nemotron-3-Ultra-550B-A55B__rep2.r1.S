.text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx                    # save callee-saved rbx

    # Arguments:
    #   rdi = n
    #   rsi = m
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = C
    #   rcx = A

    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m & -4 (vector loop limit)

    movq    %rdx, %r9               # r9 = current row of C
    movq    %rcx, %r8               # r8 = current row i of A
    xorq    %rdx, %rdx              # rdx = i = 0

.i_loop:
    movq    %rcx, %r10              # r10 = row j of A (starts at A)
    xorq    %r11, %r11              # r11 = j = 0

.j_loop:
    # Dot product of row i (r8) and row j (r10)
    vxorpd  %ymm2, %ymm2, %ymm2     # clear vector accumulator
    xorq    %rax, %rax              # k = 0

    # Vectorized part (4 doubles per iteration)
    testq   %rbx, %rbx
    je      .vector_done
.vector_loop:
    vmovupd (%r8,%rax,8), %ymm3     # load 4 elements from A[i]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3  # multiply by A[j]
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .vector_loop

.vector_done:
    # Horizontal reduction of ymm2 to scalar in xmm2 (low 64 bits)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # xmm2 now holds dot product in low 64 bits

    # Scalar tail loop (remaining k from rbx to m-1)
.scalar_loop:
    cmpq    %rsi, %rax
    jge     .scalar_done
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%r10,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rax
    jmp     .scalar_loop

.scalar_done:
    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r9,%r11,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4            # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm5            # alpha * dot
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r11,8)

    # Next j
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*m (next row of A)
    cmpq    %rdx, %r11
    jle     .j_loop

    # Next i
    incq    %rdx
    leaq    (%r8,%rsi,8), %r8       # r8 += 8*m (next row of A)
    leaq    (%r9,%rdi,8), %r9       # r9 += 8*n (next row of C)
    cmpq    %rdi, %rdx
    jl      .i_loop

    popq    %rbx
    vzeroupper
    ret
.size syrk, .-syrk
