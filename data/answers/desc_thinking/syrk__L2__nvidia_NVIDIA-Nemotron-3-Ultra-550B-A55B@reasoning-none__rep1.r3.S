.section .rodata
.align 16
const_zero:
    .quad 0, 0, 0, 0

.text
.align 32
.globl syrk
.type syrk, @function
syrk:
    .cfi_startproc
    # Prologue: Save callee-saved registers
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

    # Save arguments to callee-saved registers
    # rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    movq %rdi, %r12         # r12 = n
    movq %rsi, %r13         # r13 = m
    movq %rdx, %r14         # r14 = C
    movq %rcx, %r15         # r15 = A
    vmovapd %xmm0, %xmm12   # xmm12 = alpha (callee-saved XMM)
    vmovapd %xmm1, %xmm13   # xmm13 = beta

    # Broadcast alpha, beta to YMM for vector ops (4 doubles)
    vbroadcastsd %xmm12, %ymm12  # ymm12 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm13, %ymm13  # ymm13 = [beta, beta, beta, beta]

    # Check n > 0
    testq %r12, %r12
    jle .Lend

    xorq %rbx, %rbx         # i = 0

.Loop_i:
    cmpq %r12, %rbx
    jge .Lend

    xorq %rbp, %rbp         # j = 0

.Loop_j:
    cmpq %rbx, %rbp         # if j > i, break (lower triangle only)
    jg .Lnext_i

    # Compute A_i = A + i * m * 8
    movq %rbx, %rax
    imulq %r13, %rax        # rax = i * m
    leaq (%r15, %rax, 8), %rdi  # rdi = A_i

    # Compute A_j = A + j * m * 8
    movq %rbp, %rax
    imulq %r13, %rax        # rax = j * m
    leaq (%r15, %rax, 8), %rsi  # rsi = A_j

    # Vectorized dot product over k (4 doubles per iteration, unrolled 4x = 16 doubles)
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = accumulator
    xorq %rax, %rax               # k = 0

    # Precompute m - 15 for unrolled loop bound check (need m >= 16)
    movq %r13, %rdx
    subq $15, %rdx                # rdx = m - 15

.Loop_k_unrolled:
    cmpq %rdx, %rax
    jg .Lk_remainder_vec          # Not enough for 4x4 unroll

    # Iteration 1 (k)
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Iteration 2 (k+4)
    vmovupd 32(%rdi, %rax, 8), %ymm1
    vmovupd 32(%rsi, %rax, 8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Iteration 3 (k+8)
    vmovupd 64(%rdi, %rax, 8), %ymm1
    vmovupd 64(%rsi, %rax, 8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Iteration 4 (k+12)
    vmovupd 96(%rdi, %rax, 8), %ymm1
    vmovupd 96(%rsi, %rax, 8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $16, %rax
    jmp .Loop_k_unrolled

.Lk_remainder_vec:
    # Handle remaining k in chunks of 4 (single vector iteration)
    cmpq %r13, %rax
    jge .Lk_horiz_sum

    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rax
    jmp .Lk_remainder_vec

.Lk_horiz_sum:
    # Horizontal sum of ymm0 -> xmm0 (scalar double)
    # ymm0 = [a0,a1,a2,a3, b0,b1,b2,b3]
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 (b0..b3)
    vaddpd %xmm1, %xmm0, %xmm0        # xmm0 = [a0+b0, a1+b1, a2+b2, a3+b3]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [a0+b0+a1+b1, a2+b2+a3+b3, ...]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = sum of all 8 elements (4+4)
    # Note: if unrolled 16, we did 4 vaddpd to ymm0. The horiz sum above sums all 4*4=16 elements correctly.

    # Scalar remainder for k not multiple of 4
    vxorpd %xmm1, %xmm1, %xmm1        # xmm1 = scalar remainder sum

.Loop_k_scalar:
    cmpq %r13, %rax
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
    vmulsd %xmm12, %xmm0, %xmm0       # xmm0 = alpha * dot

    # Compute C index: i * n + j
    movq %rbx, %rax
    imulq %r12, %rax                  # rax = i * n
    addq %rbp, %rax                   # rax = i*n + j
    leaq (%r14, %rax, 8), %rdx        # rdx = &C[i,j]

    vmovsd (%rdx), %xmm1              # Load C[i,j]
    vmulsd %xmm13, %xmm1, %xmm1       # xmm1 = beta * C[i,j]
    vaddsd %xmm1, %xmm0, %xmm0        # Result
    vmovsd %xmm0, (%rdx)              # Store C[i,j]

    incq %rbp                         # j++
    jmp .Loop_j

.Lnext_i:
    incq %rbx                         # i++
    jmp .Loop_i

.Lend:
    # Epilogue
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
