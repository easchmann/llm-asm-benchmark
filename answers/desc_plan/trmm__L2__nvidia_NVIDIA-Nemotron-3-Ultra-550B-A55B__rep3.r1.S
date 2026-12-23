.section .text
.globl trmm
.type trmm, @function
trmm:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument setup (System V AMD64):
    #   rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    # ------------------------------------------------------------
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rcx, %r14          # r14 = A
    movq    %r8,  %r15          # r15 = B

    # Broadcast alpha to ymm0 (4 doubles)
    vbroadcastsd  %xmm0, %ymm0

    # Precompute strides in bytes
    leaq    (,%r12,8), %rdx     # rdx = m8 = m * 8
    leaq    (,%r13,8), %rsi     # rsi = n8 = n * 8

    # Loop-invariant base pointers
    xorq    %r10, %r10          # r10 = i = 0
    xorq    %rbx, %rbx          # rbx = i_m8 = i * m8 = 0
    movq    %r15, %r8           # r8  = B_i_ptr = B + i * n8
    movq    %r14, %r9           # r9  = A_col_base = A + i * 8

.Lloop_i:
    cmpq    %r12, %r10
    jge     .Lend_i

    # --------------------------------------------------------
    # Vectorized column loop: j = 0, 4, 8, ... while j <= n-4
    # --------------------------------------------------------
    xorq    %rcx, %rcx          # rcx = j = 0
    cmpq    $4, %r13
    jl      .Lloop_j_scalar     # if n < 4, skip vector loop entirely
    leaq    -4(%r13), %rbp      # rbp = n - 4 (last j that starts a full vector)

.Lloop_j_vec:
    cmpq    %rcx, %rbp          # unsigned: if j > n-4, exit
    jb      .Lloop_j_scalar

    # Load accumulator: B[i][j:j+3]
    vmovupd (%r8,%rcx,8), %ymm1

    # Pointers for l = i+1
    # A_ptr = A_col_base + i_m8 + m8 = A + i*8 + i*m8 + m8 = &A[i+1][i]
    leaq    (%r9,%rbx), %rax
    addq    %rdx, %rax
    # B_l_ptr = B_i_ptr + n8 + j*8 = &B[i+1][j]
    leaq    (%r8,%rsi), %rdi
    leaq    (%rdi,%rcx,8), %rdi

    movq    %r10, %r11
    incq    %r11                # r11 = l = i+1

.Lloop_l:
    cmpq    %r12, %r11
    jge     .Lend_l

    # Load A[l][i] and broadcast
    vbroadcastsd (%rax), %ymm2
    # Load B[l][j:j+3]
    vmovupd (%rdi), %ymm3
    # FMA: acc += A[l][i] * B[l][j:j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1

    # Advance to next row
    addq    %rdx, %rax          # A_ptr += m8
    addq    %rsi, %rdi          # B_l_ptr += n8
    incq    %r11
    jmp     .Lloop_l

.Lend_l:
    # Scale by alpha
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store result
    vmovupd %ymm1, (%r8,%rcx,8)

    addq    $4, %rcx            # j += 4
    jmp     .Lloop_j_vec

    # --------------------------------------------------------
    # Scalar remainder loop: j = n_vec_end ... n-1
    # --------------------------------------------------------
.Lloop_j_scalar:
    cmpq    %r13, %rcx
    jge     .Lend_j_scalar

    # Load scalar B[i][j]
    vmovsd  (%r8,%rcx,8), %xmm1

    # Pointers for l = i+1
    leaq    (%r9,%rbx), %rax
    addq    %rdx, %rax
    leaq    (%r8,%rsi), %rdi
    leaq    (%rdi,%rcx,8), %rdi

    movq    %r10, %r11
    incq    %r11

.Lloop_l_scalar:
    cmpq    %r12, %r11
    jge     .Lend_l_scalar

    vmovsd  (%rax), %xmm2       # A[l][i]
    vmovsd  (%rdi), %xmm3       # B[l][j]
    vfmadd231sd %xmm3, %xmm2, %xmm1

    addq    %rdx, %rax
    addq    %rsi, %rdi
    incq    %r11
    jmp     .Lloop_l_scalar

.Lend_l_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rcx,8)

    incq    %rcx
    jmp     .Lloop_j_scalar

.Lend_j_scalar:
    # --------------------------------------------------------
    # Advance to next row i
    # --------------------------------------------------------
    incq    %r10                # i++
    addq    %rdx, %rbx          # i_m8 += m8
    addq    %rsi, %r8           # B_i_ptr += n8
    addq    $8, %r9             # A_col_base += 8
    jmp     .Lloop_i

.Lend_i:
    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
