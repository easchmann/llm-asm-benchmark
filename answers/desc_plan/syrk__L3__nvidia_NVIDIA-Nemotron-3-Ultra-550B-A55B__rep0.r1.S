.section .text
.globl syrk
.type syrk, @function
syrk:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument copy to callee-saved registers
    #   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
    #   rdx = C, rcx = A
    # ------------------------------------------------------------
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r14          # r14 = C
    movq    %rcx, %r15          # r15 = A

    # ------------------------------------------------------------
    # Pre-compute strides (bytes)
    #   rdi = n8 = n*8, rsi = m8 = m*8
    # ------------------------------------------------------------
    leaq    (,%r12,8), %rdi     # rdi = n * 8
    leaq    (,%r13,8), %rsi     # rsi = m * 8

    # ------------------------------------------------------------
    # m_vec = largest multiple of 4 ≤ m
    # ------------------------------------------------------------
    movq    %r13, %rbx
    andq    $-4, %rbx               # rbx = m_vec

    # ------------------------------------------------------------
    # Initialize row pointers for outer loop
    #   rcx = base_i (current row of A)
    #   rdx = base_C_i (current row of C)
    #   r8  = i (loop counter)
    # ------------------------------------------------------------
    movq    %r15, %rcx          # base_i = A
    movq    %r14, %rdx          # base_C_i = C
    xorq    %r8, %r8            # i = 0

.Louter_loop:
    # ------------------------------------------------------------
    # Middle loop: for (j = 0; j <= i; ++j)
    #   r11 = base_j (current row of A for j)
    #   r9  = j (loop counter)
    # ------------------------------------------------------------
    movq    %r15, %r11          # base_j = A (j=0)
    xorq    %r9, %r9            # j = 0

.Lmiddle_loop:
    # ------------------------------------------------------------
    # Compute dot product of row i (rcx) and row j (r11)
    # Vector accumulator in ymm2, scalar index in r10 (k)
    # ------------------------------------------------------------
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = 0
    xorq    %r10, %r10              # k = 0

.Lvec_loop:
    cmpq    %rbx, %r10              # k vs m_vec
    jge     .Lvec_end

    vmovupd (%rcx,%r10,8), %ymm3    # load 4 doubles from row i
    vmovupd (%r11,%r10,8), %ymm4    # load 4 doubles from row j
    vmulpd  %ymm4, %ymm3, %ymm3     # ymm3 = element-wise product
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $4, %r10                # k += 4
    jmp     .Lvec_loop

.Lvec_end:
    # Horizontal reduction of ymm2 -> xmm2 (scalar sum in low 64 bits)
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # add low + high
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add -> sum in xmm2[0]

    # Remainder loop (k = m_vec .. m-1)
    vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = 0

.Lrem_loop:
    cmpq    %r13, %r10              # k vs m
    jge     .Lrem_end

    vmovsd  (%rcx,%r10,8), %xmm6    # A[i][k]
    vmovsd  (%r11,%r10,8), %xmm7    # A[j][k]
    vmulsd  %xmm7, %xmm6, %xmm6     # product
    vaddsd  %xmm6, %xmm5, %xmm5     # accumulate
    incq    %r10                    # k++
    jmp     .Lrem_loop

.Lrem_end:
    vaddsd  %xmm5, %xmm2, %xmm2     # xmm2 = total dot product (low 64 bits)

    # ------------------------------------------------------------
    # Update C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] address = base_C_i (rdx) + j*8
    # ------------------------------------------------------------
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm4   # xmm4 = beta * C[i][j]
    vmulsd  %xmm2, %xmm0, %xmm3          # xmm3 = alpha * dot
    vaddsd  %xmm3, %xmm4, %xmm4          # xmm4 = result
    vmovsd  %xmm4, (%rdx,%r9,8)          # store back

    # ------------------------------------------------------------
    # Middle loop increment
    # ------------------------------------------------------------
    addq    %rsi, %r11            # base_j += m8
    incq    %r9                   # j++
    cmpq    %r8, %r9              # j vs i
    jle     .Lmiddle_loop

    # ------------------------------------------------------------
    # Outer loop increment
    # ------------------------------------------------------------
    addq    %rsi, %rcx            # base_i += m8
    addq    %rdi, %rdx            # base_C_i += n8
    incq    %r8                   # i++
    cmpq    %r12, %r8             # i vs n
    jl      .Louter_loop

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper                    # clean upper YMM state for caller
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
