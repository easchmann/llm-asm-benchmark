.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument copy: RDI=m, RSI=n, XMM0=alpha, RDX=A, RCX=B
    movq    %rdi, %r12          # R12 = m
    movq    %rsi, %r13          # R13 = n
    movq    %rdx, %r14          # R14 = A base (will become A_k_start)
    movq    %rcx, %r15          # R15 = B base (will become B_k_start)

    # Broadcast alpha to YMM0 (vector) and keep in XMM0 (scalar)
    vbroadcastsd %xmm0, %ymm0

    # Compute strides in bytes: stride_B = n*8, stride_A = m*8
    movq    %r13, %r8
    salq    $3, %r8             # R8 = stride_B = n * 8
    movq    %r12, %r9
    salq    $3, %r9             # R9 = stride_A = m * 8

    # n_vec = largest multiple of 4 <= n
    movq    %r13, %rsi
    andq    $-4, %rsi           # RSI = n_vec

    # Initial row/column base pointers
    movq    %r15, %r10          # R10 = B_i_base = B (row 0)
    movq    %r14, %r11          # R11 = A_col_base = A (column 0)

    # Initial k-loop start pointers for i=0:
    # A_k_start = A + stride_A (points to A[1][0])
    # B_k_start = B + stride_B (points to B[1][0])
    leaq    (%r14, %r9, 1), %r14    # R14 = A_k_start
    leaq    (%r15, %r8, 1), %r15    # R15 = B_k_start

    xorq    %rbx, %rbx          # RBX = i = 0

.outer_loop:
    cmpq    %r12, %rbx
    jge     .outer_done

    # Vectorized loop over j (4 doubles per iteration)
    xorq    %rax, %rax          # RAX = j (element index)

.vec_loop:
    cmpq    %rsi, %rax
    jge     .vec_done

    # Load B[i][j:j+3] into YMM1
    vmovupd (%r10, %rax, 8), %ymm1

    # Initialize k-loop pointers and counter
    movq    %r14, %rcx          # RCX = A_k_ptr (running)
    movq    %r15, %rdx          # RDX = B_k_ptr (running)
    leaq    1(%rbx), %rdi       # RDI = k = i+1

.k_loop:
    cmpq    %r12, %rdi
    jge     .k_done

    # Load A[k][i] (scalar) and broadcast to YMM2
    vbroadcastsd (%rcx), %ymm2
    # Load B[k][j:j+3] into YMM3
    vmovupd (%rdx, %rax, 8), %ymm3
    # FMA: YMM1 = YMM2 * YMM3 + YMM1
    vfmadd231pd %ymm3, %ymm2, %ymm1

    addq    %r9, %rcx           # A_k_ptr += stride_A
    addq    %r8, %rdx           # B_k_ptr += stride_B
    incq    %rdi                # k++
    jmp     .k_loop
.k_done:

    # Multiply by alpha and store
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10, %rax, 8)

    addq    $4, %rax            # j += 4
    jmp     .vec_loop
.vec_done:

    # Scalar remainder loop (j from n_vec to n-1)
.scalar_loop:
    cmpq    %r13, %rax
    jge     .scalar_done

    # Load B[i][j] into XMM1
    vmovsd  (%r10, %rax, 8), %xmm1

    # Initialize k-loop
    movq    %r14, %rcx
    movq    %r15, %rdx
    leaq    1(%rbx), %rdi

.k_loop_scalar:
    cmpq    %r12, %rdi
    jge     .k_done_scalar

    vmovsd  (%rcx), %xmm2       # A[k][i]
    vmovsd  (%rdx, %rax, 8), %xmm3  # B[k][j]
    vfmadd231sd %xmm3, %xmm2, %xmm1  # XMM1 = XMM2*XMM3 + XMM1

    addq    %r9, %rcx
    addq    %r8, %rdx
    incq    %rdi
    jmp     .k_loop_scalar
.k_done_scalar:

    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10, %rax, 8)

    incq    %rax
    jmp     .scalar_loop
.scalar_done:

    # Advance outer-loop pointers for next i
    addq    %r8, %r10           # B_i_base += stride_B
    addq    $8, %r11            # A_col_base += 8 (next column)
    addq    %r9, %r14           # A_k_start += stride_A
    addq    $8, %r14            # A_k_start += 8  (total +stride_A+8)
    addq    %r8, %r15           # B_k_start += stride_B

    incq    %rbx                # i++
    jmp     .outer_loop
.outer_done:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
