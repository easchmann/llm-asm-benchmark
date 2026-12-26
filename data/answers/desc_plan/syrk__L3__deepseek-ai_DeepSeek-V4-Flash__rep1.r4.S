.section .text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, 
#           double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp              # Extra register for safety

    # Save n, m
    movq %rdi, %rbp        # rbp = n
    movq %rsi, %r14        # r14 = m

    # Save alpha and beta in callee-saved XMM registers (xmm6, xmm7)
    vmovapd %xmm0, %xmm6   # xmm6 = alpha
    vmovapd %xmm1, %xmm7   # xmm7 = beta

    # Precompute strides
    leaq (,%rbp,8), %r13   # r13 = n * 8 (C row stride)
    leaq (,%r14,8), %r12   # r12 = m * 8 (A row stride)

    # Outer loop over i = 0 to n-1
    xorq %rbx, %rbx        # rbx = i = 0
.Louter_loop:
    cmpq %rbp, %rbx
    jge .Ldone

    # Compute C_i_base = C + i*n*8
    movq %rdx, %r10
    movq %rbx, %r9
    imulq %r13, %r9
    addq %r9, %r10
    movq %r10, %r11        # r11 = C_i_base

    # Compute A_i_base = A + i*m*8
    movq %rcx, %r10
    movq %rbx, %r9
    imulq %r12, %r9
    addq %r9, %r10         # r10 = A_i_base

    # Inner loop over j = 0 to i
    xorq %rdi, %rdi        # j = 0
.Linner_loop:
    cmpq %rbx, %rdi
    jg .Lnext_row

    # C[i][j] address
    movq %r11, %r8
    movq %rdi, %rsi
    shlq $3, %rsi
    addq %rsi, %r8         # r8 = &C[i][j]

    # A_j_base = A + j*m*8
    movq %rcx, %r9
    movq %rdi, %rsi
    imulq %r12, %rsi
    addq %rsi, %r9         # r9 = A_j_base

    # Initialize sum vector to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # Dot product loop
    xorq %r13, %r13        # k = 0
.Ldot_loop:
    movq %r14, %rax
    subq %r13, %rax
    cmpq $4, %rax
    jl .Ldot_remainder

    vmovupd (%r10,%r13,8), %ymm1
    vmovupd (%r9,%r13,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %r13
    jmp .Ldot_loop

.Ldot_remainder:
    movq %r14, %r15
    cmpq %r13, %r15
    jle .Ldot_done

    movsd (%r10,%r13,8), %xmm1
    movsd (%r9,%r13,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r13
    jmp .Ldot_remainder

.Ldot_done:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Multiply sum by alpha (alpha in xmm6)
    vmulsd %xmm6, %xmm0, %xmm0

    # Load C[i][j], scale by beta, add, store
    movsd (%r8), %xmm1
    vmulsd %xmm7, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)

    incq %rdi
    jmp .Linner_loop

.Lnext_row:
    incq %rbx
    jmp .Louter_loop

.Ldone:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
