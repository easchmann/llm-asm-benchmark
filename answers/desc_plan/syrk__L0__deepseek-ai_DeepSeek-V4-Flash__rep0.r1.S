.globl syrk
.section .text

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to callee-saved registers
    movq %rdi, %r13          # r13 = n
    movq %rsi, %r12          # r12 = m
    movq %rdx, %r14          # r14 = C
    movq %rcx, %r15          # r15 = A

    # Compute byte strides
    leaq (,%r13,8), %r8      # r8 = n * 8  (C row stride)
    leaq (,%r12,8), %r9      # r9 = m * 8  (A row stride)

    # Keep alpha in xmm6 (scalar) and broadcast to ymm7
    vmovapd %xmm0, %xmm6
    vbroadcastsd %xmm0, %ymm7

    # Outer loop: i from 0 to n-1
    xorl %ebx, %ebx          # i = 0
.Louter_loop:
    cmpq %r13, %rbx
    jge .Ldone

    # Compute C row base: rdi = C + i*n*8
    movq %r14, %rdi
    movq %rbx, %rax
    imulq %r8, %rax
    addq %rax, %rdi

    # Compute A row base for current i: rsi = A + i*m*8
    movq %r15, %rsi
    movq %rbx, %rax
    imulq %r9, %rax
    addq %rax, %rsi

    # Middle loop over j: j from 0 to i
    xorl %ebp, %ebp          # j = 0
.Lj_loop:
    cmpq %rbx, %rbp
    jg .Lnext_i

    # Beta scaling: C[i*n+j] *= beta
    movq %rdi, %rax
    leaq (%rax,%rbp,8), %rcx   # address of C[i*n+j]
    movsd (%rcx), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx)

    # A row for current j: rdx = A + j*m*8
    movq %r15, %rdx
    movq %rbp, %rax
    imulq %r9, %rax
    addq %rax, %rdx

    # Vectorized accumulation over k (4 elements at a time)
    vxorps %ymm8, %ymm8, %ymm8   # vector sum = 0

    movq %r12, %rax             # k = m
    movq %rax, %rcx
    andq $-4, %rcx              # rcx = m & ~3 (multiple of 4)
    xorl %r10d, %r10d           # k_vector = 0

.Lk_vector:
    cmpq %rcx, %r10
    jge .Lk_tail_start

    # Load A[i*m + k : k+3] and A[j*m + k : k+3]
    vmovupd (%rsi,%r10,8), %ymm0
    vmovupd (%rdx,%r10,8), %ymm1

    vmulpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8

    addq $4, %r10
    jmp .Lk_vector

.Lk_tail_start:
    # Tail: scalar handling for remaining k (m mod 4)
    movq %rcx, %r10            # k = rcx (start from multiple of 4)
    vxorpd %xmm3, %xmm3, %xmm3 # scalar tail sum = 0

.Lk_tail:
    cmpq %r12, %r10
    jge .Lk_tail_done

    movsd (%rsi,%r10,8), %xmm0
    movsd (%rdx,%r10,8), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm6, %xmm0         # multiply by alpha (scalar in xmm6)
    addsd %xmm0, %xmm3

    incq %r10
    jmp .Lk_tail

.Lk_tail_done:
    # Horizontal sum of vector accumulator ymm8
    vextractf128 $1, %ymm8, %xmm4
    vaddpd %xmm4, %xmm8, %xmm5   # low + high
    vshufpd $1, %xmm5, %xmm5, %xmm4
    vaddsd %xmm4, %xmm5, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0

    # Add to C[i*n+j]
    movq %rdi, %rax
    leaq (%rax,%rbp,8), %rcx
    addsd (%rcx), %xmm0
    movsd %xmm0, (%rcx)

    incq %rbp
    jmp .Lj_loop

.Lnext_i:
    incq %rbx
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
