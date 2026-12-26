.globl syrk
.section .text

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # m
    movq %rdx, %r13          # C base
    movq %rcx, %r14          # A base

    # Keep alpha and beta in xmm8, xmm9 (use movsd for reg-to-reg)
    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9

    # Outer loop: i = 0 .. n-1
    xorl %r8d, %r8d          # i = 0
.Li_loop:
    cmpq %rbx, %r8
    jge .Ldone

    # Compute row_i base pointer: A + i*m*8
    movq %r8, %rax
    imulq %r12, %rax         # i*m
    leaq (%r14,%rax,8), %r11 # row_i

    # Middle loop: j = 0 .. i
    xorl %r9d, %r9d          # j = 0
.Lj_loop:
    cmpq %r8, %r9
    jg .Lnext_i

    # Compute row_j base pointer: A + j*m*8
    movq %r9, %rax
    imulq %r12, %rax         # j*m
    leaq (%r14,%rax,8), %r10 # row_j

    # Initialize vector accumulator to 0
    vxorpd %ymm2, %ymm2, %ymm2
    # Scalar sum for tail (kept in xmm3)
    vxorpd %xmm3, %xmm3, %xmm3

    # k-loop using AVX (4 doubles per iteration)
    xorl %esi, %esi          # k = 0
    movq %r12, %rdi
    subq $4, %rdi
    js .Lscalar_tail

.Lvector_loop:
    cmpq %rdi, %rsi
    jg .Lscalar_tail

    vmovupd (%r11,%rsi,8), %ymm0
    vmovupd (%r10,%rsi,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2

    addq $4, %rsi
    cmpq %r12, %rsi
    jl .Lvector_loop

.Lscalar_tail:
    # Handle remaining k values (1-3)
.Ltail_loop:
    cmpq %r12, %rsi
    jge .Ldone_tail

    movsd (%r11,%rsi,8), %xmm0
    movsd (%r10,%rsi,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm3
    incq %rsi
    jmp .Ltail_loop

.Ldone_tail:
    # Horizontal sum of vector accumulator ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    # total sum = vector sum + scalar tail
    vaddsd %xmm3, %xmm2, %xmm2

    # Apply beta * C[i][j] + alpha * sum
    # address of C[i][j]: C + (i*n + j)*8
    movq %r8, %rax
    imulq %rbx, %rax
    addq %r9, %rax
    leaq (%r13,%rax,8), %rdx

    movsd (%rdx), %xmm0
    movsd %xmm9, %xmm1       # beta
    mulsd %xmm1, %xmm0        # beta * C[i][j]

    movsd %xmm8, %xmm1       # alpha
    mulsd %xmm1, %xmm2        # alpha * sum

    addsd %xmm2, %xmm0        # final value
    movsd %xmm0, (%rdx)       # store back

    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
