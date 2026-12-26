.text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    #   RDI = m, RSI = n, XMM0 = alpha, RDX = A, RCX = B
    #   RBX = i (outer loop index)
    #   RBP = j (column loop index)
    #   R12 = n8 = n * 8 (row stride of B in bytes)
    #   R13 = m
    #   R14 = A (base pointer)
    #   R15 = B (base pointer)
    #   R8  = n_vec = n & ~3 (last column index that starts a full 4-double vector)
    #   R9  = n (original n, saved for scalar loop bound)
    #   R10 = k (inner loop index)
    #   R11 = m8 = m * 8 (row stride of A in bytes)
    #   YMM0 = broadcast alpha (4 copies)
    #   YMM1 = accumulator for B[i, j:j+3]
    #   YMM2 = loaded B[k, j:j+3]
    #   YMM3 = broadcast A[k, i]

    # Initialization
    movq    %rdi, %r13          # R13 = m
    movq    %rdx, %r14          # R14 = A
    movq    %rcx, %r15          # R15 = B
    movq    %rsi, %r9           # R9  = n (save for scalar loop)
    movq    %rsi, %r12
    shlq    $3, %r12            # R12 = n8 = n * 8
    movq    %r13, %r11
    shlq    $3, %r11            # R11 = m8 = m * 8
    movq    %r9, %r8
    andq    $-4, %r8            # R8 = n_vec = n & ~3
    vbroadcastsd %xmm0, %ymm0   # YMM0 = {alpha, alpha, alpha, alpha}

    # Outer loop over i = 0 .. m-1
    xorq    %rbx, %rbx          # i = 0
.i_loop:
    cmpq    %r13, %rbx
    jge     .done               # if i >= m, exit

    # Address of column i of A: A_col = A + i*8
    leaq    (%r14,%rbx,8), %rax # RAX = &A[i] (first element of column i)

    # Address of row i of B: B_row_i = B + i * n8
    movq    %r12, %rdi
    imulq   %rbx, %rdi          # RDI = i * n8
    addq    %r15, %rdi          # RDI = B + i * n8

    # ---------- Vectorized j loop (step 4) ----------
    xorq    %rbp, %rbp          # j = 0
.j_vec_loop:
    cmpq    %r8, %rbp
    jge     .j_scalar_loop      # if j >= n_vec, go to scalar remainder

    # Load B[i, j:j+3] into YMM1
    vmovupd (%rdi,%rbp,8), %ymm1

    # ---------- Inner k loop (k = i+1 .. m-1) ----------
    leaq    1(%rbx), %r10       # k = i+1
.k_loop:
    cmpq    %r13, %r10
    jge     .k_done             # if k >= m, done

    # Broadcast A[k, i] = A[k*m + i] = A_col + k*m8
    movq    %r11, %rcx
    imulq   %r10, %rcx          # RCX = k * m8
    addq    %rax, %rcx          # RCX = A_col + k*m8
    vbroadcastsd (%rcx), %ymm3

    # Address of row k of B: B_row_k = B + k * n8
    movq    %r12, %rsi
    imulq   %r10, %rsi          # RSI = k * n8
    addq    %r15, %rsi          # RSI = B + k * n8

    # Load B[k, j:j+3] into YMM2
    vmovupd (%rsi,%rbp,8), %ymm2

    # FMA: YMM1 += YMM3 * YMM2
    vfmadd231pd %ymm2, %ymm3, %ymm1

    incq    %r10
    jmp     .k_loop
.k_done:

    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store back to B[i, j:j+3]
    vmovupd %ymm1, (%rdi,%rbp,8)

    addq    $4, %rbp            # j += 4
    jmp     .j_vec_loop

    # ---------- Scalar remainder j loop ----------
.j_scalar_loop:
    cmpq    %r9, %rbp
    jge     .next_i             # if j >= n, done with this i

    # Load scalar B[i, j]
    movsd   (%rdi,%rbp,8), %xmm1

    # Inner k loop (scalar)
    leaq    1(%rbx), %r10       # k = i+1
.k_scalar_loop:
    cmpq    %r13, %r10
    jge     .k_scalar_done

    # Load A[k, i] (scalar)
    movq    %r11, %rcx
    imulq   %r10, %rcx          # RCX = k * m8
    addq    %rax, %rcx          # RCX = A_col + k*m8
    movsd   (%rcx), %xmm3

    # Load B[k, j] (scalar)
    movq    %r12, %rsi
    imulq   %r10, %rsi          # RSI = k * n8
    addq    %r15, %rsi          # RSI = B + k * n8
    movsd   (%rsi,%rbp,8), %xmm2

    # XMM1 += XMM3 * XMM2
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    incq    %r10
    jmp     .k_scalar_loop
.k_scalar_done:

    # Multiply by alpha
    mulsd   %xmm0, %xmm1

    # Store back
    movsd   %xmm1, (%rdi,%rbp,8)

    incq    %rbp
    jmp     .j_scalar_loop

.next_i:
    incq    %rbx
    jmp     .i_loop

.done:
    vzeroupper                  # Clean up AVX state
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
