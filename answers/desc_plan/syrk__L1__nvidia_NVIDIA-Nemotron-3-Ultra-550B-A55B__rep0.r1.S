.text
.globl syrk
.type syrk, @function
syrk:
    .cfi_startproc
    # Prologue: save callee-saved registers
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    # Save arguments to callee-saved registers
    movq    %rdi, %r13            # n
    movq    %rsi, %r12            # m
    vmovapd %xmm0, %xmm5          # alpha
    vmovapd %xmm1, %xmm6          # beta
    movq    %rdx, %r15            # base_C
    movq    %rcx, %r14            # base_A

    # Compute strides: stride_A = m*8, stride_C = n*8
    movq    %r12, %rsi
    salq    $3, %rsi              # stride_A = m * 8
    movq    %r13, %rdi
    salq    $3, %rdi              # stride_C = n * 8

    # Initialize row pointers for outer loop
    movq    %r14, %r8             # rowA_i = base_A
    movq    %r15, %r9             # rowC_i = base_C

    # Outer loop over i (0 .. n-1)
    xorq    %rbx, %rbx            # i = 0

.outer_loop:
    cmpq    %r13, %rbx
    jge     .outer_done

    # Middle loop setup: j = 0, rowA_j = base_A, ptr_C_ij = rowC_i
    xorq    %rbp, %rbp            # j = 0
    movq    %r14, %r10            # rowA_j = base_A
    movq    %r9, %r11             # ptr_C_ij = rowC_i

.middle_loop:
    cmpq    %rbx, %rbp
    jg      .middle_done

    # Dot product of row i (r8) and row j (r10) of A, length m (r12)
    # Vectorized part (4 doubles per iteration)
    movq    %r12, %rcx
    shrq    $2, %rcx              # rcx = m / 4
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorq    %rax, %rax            # byte offset = 0

.vector_loop:
    testq   %rcx, %rcx
    jz      .vector_done
    vmovupd (%r8,%rax), %ymm1     # load A[i][k..k+3]
    vmovupd (%r10,%rax), %ymm2    # load A[j][k..k+3]
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $32, %rax             # advance by 4*8 bytes
    decq    %rcx
    jnz     .vector_loop

.vector_done:
    # Horizontal reduction of ymm0 (4 lanes) -> xmm0 (scalar sum)
    vextractf128 $1, %ymm0, %xmm1 # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0   # add high to low -> 2 lanes
    vhaddpd %xmm0, %xmm0, %xmm0   # horizontal add -> both lanes = total sum

    # Remainder loop (m % 4 elements)
    movl    %r12d, %ecx
    andl    $3, %ecx              # ecx = m % 4
    testl   %ecx, %ecx
    jz      .remainder_done

.remainder_loop:
    vmovsd  (%r8,%rax), %xmm1
    vmovsd  (%r10,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    decl    %ecx
    jnz     .remainder_loop

.remainder_done:
    # Update C[i][j] = beta*C[i][j] + alpha*dot
    vmulsd  %xmm5, %xmm0, %xmm0           # dot * alpha
    vmovsd  (%r11), %xmm1                 # load C[i][j]
    vmulsd  %xmm6, %xmm1, %xmm1           # C[i][j] * beta
    vaddsd  %xmm1, %xmm0, %xmm0           # result
    vmovsd  %xmm0, (%r11)                 # store

    # Next j
    incq    %rbp
    addq    %rsi, %r10                    # rowA_j += stride_A
    addq    $8, %r11                      # ptr_C_ij += 8
    jmp     .middle_loop

.middle_done:
    # Next i
    incq    %rbx
    addq    %rsi, %r8                     # rowA_i += stride_A
    addq    %rdi, %r9                     # rowC_i += stride_C
    jmp     .outer_loop

.outer_done:
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .cfi_endproc
.size syrk, .-syrk
