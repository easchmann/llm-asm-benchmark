.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers and set up stack frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp            # space for saved parameters and temporaries

    # Save integer parameters (ni, nj, nk, nl) on stack
    movq    %rdi, 0(%rsp)        # ni
    movq    %rsi, 8(%rsp)        # nj
    movq    %rdx, 16(%rsp)       # nk
    movq    %rcx, 24(%rsp)       # nl

    # Load pointer arguments B, C, D from caller's stack (relative to %rbp)
    movq    16(%rbp), %r15       # B_base
    movq    24(%rbp), %r10       # C_base
    movq    32(%rbp), %r11       # D_base

    # Save C_base and D_base in local stack space
    movq    %r10, 32(%rsp)
    movq    %r11, 40(%rsp)

    # Compute strides in bytes (multiply by 8)
    movq    16(%rsp), %rbx       # nk
    salq    $3, %rbx             # A_stride = nk*8
    movq    8(%rsp), %rbp        # nj
    salq    $3, %rbp             # B_stride = tmp_stride = nj*8
    movq    24(%rsp), %r12       # nl
    salq    $3, %r12             # C_stride = D_stride = nl*8

    # Save base pointers in callee-saved registers
    movq    %r8, %r13            # tmp_base
    movq    %r9, %r14            # A_base
    # B_base already in %r15

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0    # alpha
    vbroadcastsd %xmm1, %ymm1    # beta
    vxorpd      %ymm2, %ymm2, %ymm2   # zero vector

    # ============================================================
    # Step 1: tmp = alpha * (A * B)
    # ============================================================
    # Load loop constants
    movq    0(%rsp), %r11        # ni -> i_counter
    movq    8(%rsp), %r9         # nj (constant)
    movq    16(%rsp), %r10       # nk (constant)

    # Initialize row pointers
    movq    %r13, %rax           # tmp_row = tmp_base
    movq    %r14, %rcx           # A_row = A_base

.L_i_loop:
    # Zero tmp_row
    movq    %rax, %rdi           # ptr = tmp_row
    movq    %r9, %rsi            # j_counter = nj
.L_zero_loop:
    cmpq    $4, %rsi
    jl      .L_zero_rem
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    subq    $4, %rsi
    jmp     .L_zero_loop
.L_zero_rem:
    testq   %rsi, %rsi
    jz      .L_zero_done
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rsi
    jmp     .L_zero_rem
.L_zero_done:

    # k loop
    movq    %r10, %rsi           # k_counter = nk
    movq    %rcx, %rdx           # A_ptr = A_row
    movq    %r15, %rdi           # B_row = B_base
.L_k_loop:
    vbroadcastsd (%rdx), %ymm3   # broadcast A[i][k]
    vmovsd      %xmm3, %xmm6     # keep scalar copy for remainder

    # j loop (vectorized by 4)
    movq    %rax, %r8            # tmp_ptr = tmp_row
    movq    %r9, %r10            # j_counter = nj
.L_j_loop:
    cmpq    $4, %r10
    jl      .L_j_rem
    vmovupd (%rdi), %ymm4        # load B[k][j:j+4]
    vmulpd  %ymm3, %ymm4, %ymm4  # multiply by A[i][k]
    vmovupd (%r8), %ymm5         # load tmp[i][j:j+4]
    vaddpd  %ymm4, %ymm5, %ymm5  # accumulate
    vmovupd %ymm5, (%r8)         # store
    addq    $32, %rdi
    addq    $32, %r8
    subq    $4, %r10
    jmp     .L_j_loop
.L_j_rem:
    testq   %r10, %r10
    jz      .L_j_done
    movsd   (%rdi), %xmm4
    vmulsd  %xmm6, %xmm4, %xmm4
    addsd   (%r8), %xmm4
    movsd   %xmm4, (%r8)
    addq    $8, %rdi
    addq    $8, %r8
    decq    %r10
    jmp     .L_j_rem
.L_j_done:

    addq    $8, %rdx             # next A element
    addq    %rbp, %rdi           # next B row (B_stride)
    decq    %rsi
    jnz     .L_k_loop

    # Scale tmp_row by alpha
    movq    %rax, %rdi           # ptr = tmp_row
    movq    %r9, %rsi            # j_counter = nj
.L_scale_loop:
    cmpq    $4, %rsi
    jl      .L_scale_rem
    vmovupd (%rdi), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)
    addq    $32, %rdi
    subq    $4, %rsi
    jmp     .L_scale_loop
.L_scale_rem:
    testq   %rsi, %rsi
    jz      .L_scale_done
    movsd   (%rdi), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    movsd   %xmm4, (%rdi)
    addq    $8, %rdi
    decq    %rsi
    jmp     .L_scale_rem
.L_scale_done:

    # Advance to next row
    addq    %rbp, %rax           # tmp_row += tmp_stride
    addq    %rbx, %rcx           # A_row += A_stride
    decq    %r11
    jnz     .L_i_loop

    # ============================================================
    # Step 2: D = beta * D + tmp * C
    # ============================================================
    # Reload constants and bases
    movq    0(%rsp), %r11        # ni -> i_counter
    movq    24(%rsp), %r10       # nl (will reload per j)
    movq    32(%rsp), %rsi       # C_row = C_base
    movq    40(%rsp), %rdi       # D_row = D_base
    movq    %r13, %rax           # tmp_row = tmp_base
    # %r9 still holds nj, %r12 = C_stride, %rbp = tmp_stride

.L_i_loop2:
    # Scale D_row by beta
    movq    %rdi, %r8            # ptr = D_row
    movq    24(%rsp), %rcx       # l_counter = nl
.L_scale_D_loop2:
    cmpq    $4, %rcx
    jl      .L_scale_D_rem2
    vmovupd (%r8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r8)
    addq    $32, %r8
    subq    $4, %rcx
    jmp     .L_scale_D_loop2
.L_scale_D_rem2:
    testq   %rcx, %rcx
    jz      .L_scale_D_done2
    movsd   (%r8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    movsd   %xmm4, (%r8)
    addq    $8, %r8
    decq    %rcx
    jmp     .L_scale_D_rem2
.L_scale_D_done2:

    # j loop
    movq    %r9, %rcx            # j_counter = nj
    movq    %rax, %rdx           # tmp_ptr = tmp_row
.L_j_loop2:
    # Load tmp[i][j] and broadcast
    movsd   (%rdx), %xmm7
    vbroadcastsd %xmm7, %ymm7

    # l loop
    movq    %rsi, %r8            # C_ptr = C_row
    movq    %rdi, %rbx           # D_ptr = D_row (use %rbx as temp)
    movq    24(%rsp), %r10       # l_counter = nl
.L_l_loop2:
    cmpq    $4, %r10
    jl      .L_l_rem2
    vmovupd (%r8), %ymm4         # load C[j][l:l+4]
    vmulpd  %ymm7, %ymm4, %ymm4  # multiply by tmp[i][j]
    vmovupd (%rbx), %ymm5        # load D[i][l:l+4]
    vaddpd  %ymm4, %ymm5, %ymm5  # accumulate
    vmovupd %ymm5, (%rbx)        # store
    addq    $32, %r8
    addq    $32, %rbx
    subq    $4, %r10
    jmp     .L_l_loop2
.L_l_rem2:
    testq   %r10, %r10
    jz      .L_l_done2
    movsd   (%r8), %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    addsd   (%rbx), %xmm4
    movsd   %xmm4, (%rbx)
    addq    $8, %r8
    addq    $8, %rbx
    decq    %r10
    jmp     .L_l_rem2
.L_l_done2:

    # Next j
    addq    $8, %rdx             # tmp_ptr += 8
    addq    %r12, %rsi           # C_row += C_stride
    decq    %rcx
    jnz     .L_j_loop2

    # Next i
    addq    %rbp, %rax           # tmp_row += tmp_stride
    addq    %r12, %rdi           # D_row += D_stride
    decq    %r11
    jnz     .L_i_loop2

    # ============================================================
    # Epilogue
    # ============================================================
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
