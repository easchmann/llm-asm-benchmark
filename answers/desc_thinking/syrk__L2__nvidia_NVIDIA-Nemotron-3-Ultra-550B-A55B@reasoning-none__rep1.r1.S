.section .rodata
.align 16
const_zero:
    .quad 0, 0, 0, 0

.text
.align 16
.globl syrk
.type syrk, @function
syrk:
    .cfi_startproc
    pushq %rbp
    .cfi_def_cfa_offset 16
    pushq %rbx
    .cfi_def_cfa_offset 24
    pushq %r12
    .cfi_def_cfa_offset 32
    pushq %r13
    .cfi_def_cfa_offset 40
    pushq %r14
    .cfi_def_cfa_offset 48
    pushq %r15
    .cfi_def_cfa_offset 56

    # Save arguments
    movq %rdi, %r8          # n
    movq %rsi, %r9          # m
    movq %rdx, %r10         # C
    movq %rcx, %r11         # A
    vmovsd %xmm0, %xmm3     # alpha
    vmovsd %xmm1, %xmm4     # beta

    # Broadcast alpha/beta to YMM for potential vector use (not used in this version but kept)
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    # Check n > 0
    testq %r8, %r8
    jle .Lend

    xorq %r12, %r12         # i = 0

.Loop_i:
    cmpq %r8, %r12
    jge .Lend

    xorq %r13, %r13         # j = 0

.Loop_j:
    cmpq %r12, %r13
    jg .Lnext_i

    # Compute row pointers for A
    # A_i = A + i * m
    movq %r12, %rax
    imulq %r9, %rax         # i * m
    leaq (%r11, %rax, 8), %rdi  # A_i

    # A_j = A + j * m
    movq %r13, %rax
    imulq %r9, %rax         # j * m
    leaq (%r11, %rax, 8), %rsi  # A_j

    # Vectorized dot product over k (4 doubles at a time)
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = vector accumulator
    xorq %rax, %rax               # k = 0

.Loop_k_vec:
    cmpq %r9, %rax
    jge .Lk_remainder_setup

    # Check if at least 4 elements remain
    leaq 4(%rax), %rdx
    cmpq %r9, %rdx
    jg .Lk_remainder_setup

    vmovupd (%rdi, %rax, 8), %ymm1    # Load A[i, k:k+4]
    vmovupd (%rsi, %rax, 8), %ymm2    # Load A[j, k:k+4]
    vmulpd %ymm2, %ymm1, %ymm1        # Multiply
    vaddpd %ymm1, %ymm0, %ymm0        # Accumulate
    addq $4, %rax
    jmp .Loop_k_vec

.Lk_remainder_setup:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = sum of 4 elements

    vxorpd %xmm1, %xmm1, %xmm1        # Scalar remainder accumulator

.Loop_k_scalar:
    cmpq %r9, %rax
    jge .Lk_done
    vmovsd (%rdi, %rax, 8), %xmm2
    vmovsd (%rsi, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rax
    jmp .Loop_k_scalar

.Lk_done:
    # Combine vector and scalar parts
    vaddsd %xmm1, %xmm0, %xmm0        # xmm0 = dot product

    # C[i,j] = alpha * dot + beta * C[i,j]
    vmulsd %xmm3, %xmm0, %xmm0        # alpha * dot

    # Compute C index: i * n + j
    movq %r12, %rax
    imulq %r8, %rax                   # i * n
    addq %r13, %rax                   # + j
    leaq (%r10, %rax, 8), %rdx        # &C[i,j]

    vmovsd (%rdx), %xmm1              # Load C[i,j]
    vmulsd %xmm4, %xmm1, %xmm1        # beta * C[i,j]
    vaddsd %xmm1, %xmm0, %xmm0        # Result
    vmovsd %xmm0, (%rdx)              # Store C[i,j]

    incq %r13
    jmp .Loop_j

.Lnext_i:
    incq %r12
    jmp .Loop_i

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    .cfi_def_cfa_offset 8
    ret

.size syrk, .-syrk
.cfi_endproc
