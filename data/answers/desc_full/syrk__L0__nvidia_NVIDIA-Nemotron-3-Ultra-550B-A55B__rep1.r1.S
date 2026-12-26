.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers and align stack
    pushq   %rax            # dummy push for 16-byte stack alignment
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters in callee-saved registers
    movq    %rdi, %rbx          # n
    movq    %rsi, %rbp          # m
    movq    %rdx, %r12          # C
    movq    %rcx, %r13          # A
    vmovapd %xmm0, %xmm4        # preserve alpha in %xmm4
    vmovapd %xmm1, %xmm5        # preserve beta  in %xmm5

    # Broadcast beta to all lanes of a YMM register for vectorized scaling
    vbroadcastsd %xmm5, %ymm5   # %ymm5 = [beta, beta, beta, beta]

    # Outer loop over i = 0 .. n-1
    xorq    %r14, %r14          # i = 0
.loop_i:
    cmpq    %rbx, %r14
    jge     .end_i

    # Compute base address of C row i: C + i * n * 8
    movq    %r14, %rax
    imulq   %rbx, %rax          # i * n
    shlq    $3, %rax            # *8
    addq    %r12, %rax          # %rax = &C[i][0]
    movq    %rax, %r11          # save C_row_base in %r11

    # Scale lower triangle of row i (j = 0 .. i) by beta
    xorq    %r15, %r15          # j = 0
.scale_loop:
    # Check if we can process 4 elements (j+3 <= i)
    leaq    3(%r15), %rcx
    cmpq    %r14, %rcx
    jg      .scale_remainder
    # Vectorized scale: load 4 doubles, multiply by beta, store
    vmovupd (%r11,%r15,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .scale_loop

.scale_remainder:
    cmpq    %r14, %r15
    jg      .scale_done
    # Scalar scale for remaining elements
    vmovsd  (%r11,%r15,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r15,8)
    incq    %r15
    jmp     .scale_remainder

.scale_done:

    # Compute base address of A row i: A + i * m * 8
    movq    %r14, %rax
    imulq   %rbp, %rax          # i * m
    shlq    $3, %rax            # *8
    addq    %r13, %rax
    movq    %rax, %r8           # %r8 = A_i_base

    # Loop over j = 0 .. i
    xorq    %r15, %r15          # j = 0
.dot_j_loop:
    cmpq    %r14, %r15
    jg      .end_dot_j_loop

    # Compute base address of A row j: A + j * m * 8
    movq    %r15, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    addq    %r13, %rax
    movq    %rax, %r9           # %r9 = A_j_base

    # Dot product of A_i and A_j over k = 0 .. m-1
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator
    xorq    %r10, %r10          # k = 0

.dot_k_vec_loop:
    # Vectorized loop (4 elements per iteration)
    leaq    3(%r10), %rcx
    cmpq    %rbp, %rcx
    jge     .dot_k_vec_done
    vmovupd (%r8,%r10,8), %ymm1
    vmovupd (%r9,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .dot_k_vec_loop

.dot_k_vec_done:
    # Horizontal sum of the 4 doubles in %ymm0 -> %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # %xmm0 now holds the vector sum in its low 64 bits

    # Scalar remainder for k not multiple of 4
    vxorpd  %xmm3, %xmm3, %xmm3 # scalar accumulator
.dot_k_scalar_loop:
    cmpq    %rbp, %r10
    jge     .dot_k_scalar_done
    vmovsd  (%r8,%r10,8), %xmm1
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %r10
    jmp     .dot_k_scalar_loop

.dot_k_scalar_done:
    vaddsd  %xmm3, %xmm0, %xmm0 # %xmm0 = total dot product

    # Multiply by alpha
    vmulsd  %xmm4, %xmm0, %xmm0

    # Add to C[i][j]
    vmovsd  (%r11,%r15,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%r15,8)

    incq    %r15
    jmp     .dot_j_loop

.end_dot_j_loop:

    incq    %r14
    jmp     .loop_i

.end_i:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %rax
    ret

.size syrk, .-syrk
