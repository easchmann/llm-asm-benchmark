.section .text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx                    # save callee-saved rbx

    movq    %rdx, %r9               # r9 = C (current row pointer)
    movq    %rcx, %r8               # r8 = A (row i pointer)
    movq    %rsi, %rbx              # rbx = m
    andq    $-4, %rbx               # rbx = m & -4 (vector loop limit)
    xorq    %rdx, %rdx              # rdx = i = 0

.L_outer_loop:
    cmpq    %rdi, %rdx              # compare i with n
    jge     .L_outer_end            # if i >= n, done

    movq    %rcx, %r10              # r10 = row j pointer = A
    xorq    %r11, %r11              # r11 = j = 0

.L_inner_loop:
    cmpq    %rdx, %r11              # compare j with i
    jg      .L_inner_end            # if j > i, end inner loop

    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xorq    %rax, %rax              # rax = k = 0
    testq   %rbx, %rbx
    jz      .L_vector_done          # skip vector loop if m < 4

.L_vector_loop:
    vmovupd (%r8,%rax,8), %ymm3     # load 4 doubles from A[i][k]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3 # multiply with A[j][k]
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $4, %rax                # k += 4
    cmpq    %rbx, %rax
    jl      .L_vector_loop

.L_vector_done:
    # Horizontal sum of ymm2 -> xmm3
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2     # hadd low 128
    vmovq   %xmm2, %xmm3            # xmm3 = vector sum (scalar)

    # Scalar tail loop
    movq    %rbx, %rax              # k = rbx
    cmpq    %rsi, %rax
    jge     .L_scalar_done

.L_scalar_loop:
    vmovsd  (%r8,%rax,8), %xmm4     # load A[i][k]
    vmulsd  (%r10,%rax,8), %xmm4, %xmm4 # multiply A[j][k]
    vaddsd  %xmm4, %xmm3, %xmm3     # accumulate
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_scalar_loop

.L_scalar_done:
    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r9,%r11,8), %xmm4     # load C[i][j]
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * C[i][j]
    vmulsd  %xmm0, %xmm3, %xmm3     # alpha * dot
    vaddsd  %xmm3, %xmm4, %xmm4     # sum
    vmovsd  %xmm4, (%r9,%r11,8)     # store C[i][j]

    incq    %r11                    # j++
    leaq    (%r10,%rsi,8), %r10     # r10 += m*8 (next row of A)
    jmp     .L_inner_loop

.L_inner_end:
    incq    %rdx                    # i++
    leaq    (%r8,%rsi,8), %r8       # r8 += m*8 (next row of A)
    leaq    (%r9,%rdi,8), %r9       # r9 += n*8 (next row of C)
    jmp     .L_outer_loop

.L_outer_end:
    popq    %rbx
    vzeroupper
    ret
