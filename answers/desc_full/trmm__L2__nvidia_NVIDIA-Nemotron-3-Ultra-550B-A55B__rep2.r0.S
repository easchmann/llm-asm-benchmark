.text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B
    # xmm0 = alpha (already in xmm0)
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha, alpha, alpha, alpha]

    # Prepare for vectorized column loop (process 4 columns at a time)
    movq    %r13, %rbx
    subq    $4, %rbx            # rbx = n - 4
    jl      .col_cleanup        # if n < 4, skip vector loop
    xorq    %r8, %r8            # r8 = j (column chunk index)

.col_loop_vec:
    # Initialize pB = B + (m-1)*n + j
    movq    %r12, %rax
    decq    %rax                # m-1
    imulq   %r13, %rax          # (m-1)*n
    leaq    (%r15,%rax,%r8), %r9    # r9 = pB (points to row m-1, columns j..j+3)

    # i loop: i from m-1 down to 0
    movq    %r12, %r10
    decq    %r10                # r10 = i = m-1

.i_loop_vec:
    # Load B[i][j..j+3] into ymm1
    vmovupd (%r9), %ymm1

    # Prepare k loop: k from i+1 to m-1
    leaq    1(%r10), %r11       # k = i+1
    imulq   %r12, %r11          # k*m
    addq    %r10, %r11          # k*m + i
    addq    %r14, %r11          # r11 = pA_start = A + k*m + i

    leaq    1(%r10), %rdx       # k = i+1
    imulq   %r13, %rdx          # k*n
    addq    %r8, %rdx           # + j
    addq    %r15, %rdx          # rdx = pBk_start = B + k*n + j

    movq    %r12, %rcx
    subq    %r10, %rcx          # m - i
    decq    %rcx                # m - i - 1 (iteration count)
    testq   %rcx, %rcx
    jle     .k_loop_end_vec

.k_loop_vec:
    # Load A[k][i] (scalar) and broadcast
    vmovsd  (%r11), %xmm2
    vbroadcastsd %xmm2, %ymm2
    # Load B[k][j..j+3] (4 doubles)
    vmovupd (%rdx), %ymm3
    # Multiply and accumulate: ymm1 += ymm2 * ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    # Increment pointers for next k
    addq    %r12, %r11          # pA += m
    addq    %r13, %rdx          # pBk += n
    decq    %rcx
    jne     .k_loop_vec

.k_loop_end_vec:
    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store result to B[i][j..j+3]
    vmovupd %ymm1, (%r9)

    # Move to previous row (i-1)
    subq    %r13, %r9           # pB -= n
    decq    %r10
    jns     .i_loop_vec         # while i >= 0

    # Next column chunk
    addq    $4, %r8
    cmpq    %rbx, %r8
    jle     .col_loop_vec

.col_cleanup:
    # Scalar cleanup for remaining columns (j from r8 to n-1)
    cmpq    %r13, %r8
    jge     .done

.col_loop_scalar:
    # Initialize pB = B + (m-1)*n + j
    movq    %r12, %rax
    decq    %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,%r8), %r9    # r9 = pB

    # i loop: i from m-1 down to 0
    movq    %r12, %r10
    decq    %r10                # i = m-1

.i_loop_scalar:
    vmovsd  (%r9), %xmm1        # sum = B[i][j]

    # Prepare k loop
    leaq    1(%r10), %r11       # k = i+1
    imulq   %r12, %r11          # k*m
    addq    %r10, %r11
    addq    %r14, %r11          # r11 = pA_start

    leaq    1(%r10), %rdx       # k = i+1
    imulq   %r13, %rdx          # k*n
    addq    %r8, %rdx
    addq    %r15, %rdx          # rdx = pBk_start

    movq    %r12, %rcx
    subq    %r10, %rcx
    decq    %rcx                # m - i - 1
    testq   %rcx, %rcx
    jle     .k_loop_end_scalar

.k_loop_scalar:
    vmovsd  (%r11), %xmm2       # A[k][i]
    vmovsd  (%rdx), %xmm3       # B[k][j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    addq    %r12, %r11
    addq    %r13, %rdx
    decq    %rcx
    jne     .k_loop_scalar

.k_loop_end_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1 # multiply by alpha
    vmovsd  %xmm1, (%r9)        # store result

    subq    %r13, %r9
    decq    %r10
    jns     .i_loop_scalar

    # Next column
    incq    %r8
    cmpq    %r13, %r8
    jl      .col_loop_scalar

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
