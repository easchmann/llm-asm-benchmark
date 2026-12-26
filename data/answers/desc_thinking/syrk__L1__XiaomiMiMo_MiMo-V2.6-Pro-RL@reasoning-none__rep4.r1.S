    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = long n
    # rsi = long m
    # xmm0 = double alpha
    # xmm1 = double beta
    # rdx = double *C
    # rcx = const double *A

    # Callee-saved registers used: rbx, r12, r13, r14, r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Keep original arguments in registers we don't need to modify often
    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r9           # r9 = m
    movq    %rdx, %r10          # r10 = C_base
    movq    %rcx, %r11          # r11 = A_base

    # Broadcast scalars to YMM for vector operations and keep scalar forms
    vbroadcastsd %xmm0, %ymm14  # ymm14 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm15  # ymm15 = [beta, beta, beta, beta]
    movsd   %xmm0, %xmm12       # xmm12 = alpha
    movsd   %xmm1, %xmm13       # xmm13 = beta

    xorq    %rbx, %rbx          # i = 0

.L_loop_i:
    cmpq    %r8, %rbx
    jge     .L_done

    # Row pointers for i
    # C_row_i = C + i*n*8
    movq    %rbx, %rax
    imulq   %r8, %rax
    leaq    (%r10, %rax, 8), %r12   # r12 = &C[i][0]

    # A_row_i = A + i*m*8
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %r13   # r13 = &A[i][0]
    
    xorq    %r15, %r15          # j = 0

.L_loop_j:
    cmpq    %rbx, %r15
    jg      .L_next_i           # if j > i, break

    # --- Dot Product (A_i · A_j) ---
    # C_ij pointer
    leaq    (%r12, %r15, 8), %rdx   # rdx = &C[i][j]

    # A_row_j = A + j*m*8
    movq    %r15, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %rsi   # rsi = &A[j][0]

    vxorpd  %ymm0, %ymm0, %ymm0 # acc_vec = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # acc_scal = 0

    movq    %r9, %rax           # len = m
    shrq    $2, %rax            # len / 4
    testq   %rax, %rax
    jz      .L_dot_rem

.L_dot_vec:
    vmovupd (%r13), %ymm2       # ymm2 = A_i[k..k+3]
    vmovupd (%rsi), %ymm3       # ymm3 = A_j[k..k+3]
    vmulpd  %ymm2, %ymm3, %ymm2 # ymm2 = A_i * A_j
    vaddpd  %ymm2, %ymm0, %ymm0 # acc += ...
    
    addq    $32, %r13
    addq    $32, %rsi
    decq    %rax
    jnz     .L_dot_vec

.L_dot_rem:
    movq    %r9, %rax
    andq    $3, %rax            # rem = m % 4
    testq   %rax, %rax
    jz      .L_dot_reduce

.L_dot_scal_loop:
    movsd   (%r13), %xmm2
    mulsd   (%rsi), %xmm2
    addsd   %xmm2, %xmm1        # acc_scal += ...
    addq    $8, %r13
    addq    $8, %rsi
    decq    %rax
    jnz     .L_dot_scal_loop

.L_dot_reduce:
    # Reduce vector accumulator ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = high 128 bits
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = low 2 + high 2 = [b0+b2, b1+b3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [b0+b2+b1+b3, ...]
    addsd   %xmm1, %xmm0            # Add scalar remainder

    # --- Update C[i][j] ---
    mulsd   %xmm12, %xmm0           # xmm0 = alpha * dot
    movsd   (%rdx), %xmm2           # xmm2 = C[i][j]
    mulsd   %xmm13, %xmm2           # xmm2 = beta * C[i][j]
    addsd   %xmm0, %xmm2            # xmm2 = beta*C + alpha*dot
    movsd   %xmm2, (%rdx)           # Store back

    # --- Restore A row i pointer for the next j ---
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %r13   # Reset r13 to &A[i][0]

    incq    %r15                    # j++
    jmp     .L_loop_j

.L_next_i:
    incq    %rbx                    # i++
    jmp     .L_loop_i

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    
    ret

    .size syrk, .-syrk
