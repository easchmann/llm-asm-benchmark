.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved GPRs
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Allocate space for callee-saved XMMs (xmm6-xmm9)
    sub $64, %rsp
    movupd %xmm6, (%rsp)
    movupd %xmm7, 16(%rsp)
    movupd %xmm8, 32(%rsp)
    movupd %xmm9, 48(%rsp)

    # Load x and y pointers from stack
    mov 120(%rsp), %rbp    # x
    mov 128(%rsp), %rbx    # y

    # Save arguments in callee-saved registers
    mov %rdi, %r12         # n
    mov %rcx, %r13         # A
    mov %r8, %r14          # B
    mov %r9, %r15          # tmp

    # Compute row_size = n * 8 bytes
    mov %r12, %rsi
    shl $3, %rsi           # rsi = row_size

    # Initialize row counter i = 0
    xor %ecx, %ecx

.Lrow_loop:
    cmp %r12, %rcx
    jge .Lend

    # Zero accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # vector accA
    vxorpd %ymm3, %ymm3, %ymm3   # vector accB
    vxorpd %xmm6, %xmm6, %xmm6   # scalar accA remainder
    vxorpd %xmm7, %xmm7, %xmm7   # scalar accB remainder

    # Inner loop: j = 0
    xor %r9d, %r9d

    # If n < 4, skip vector loop
    mov %r12, %rdx
    sub $4, %rdx
    jl .Lscalar_loop

.Lvector_loop:
    cmp %rdx, %r9
    jg .Lscalar_loop

    # Load x[j..j+3] into ymm4
    vmovupd (%rbp,%r9,8), %ymm4

    # A row * x
    vmovupd (%r13,%r9,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # B row * x
    vmovupd (%r14,%r9,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    add $4, %r9
    jmp .Lvector_loop

.Lscalar_loop:
    cmp %r12, %r9
    jge .Ldone_inner

    # Scalar remainder
    movsd (%r13,%r9,8), %xmm4   # A[i][j]
    movsd (%r14,%r9,8), %xmm5   # B[i][j]
    movsd (%rbp,%r9,8), %xmm8   # x[j]

    mulsd %xmm8, %xmm4
    addsd %xmm4, %xmm6          # scalar accA
    mulsd %xmm8, %xmm5
    addsd %xmm5, %xmm7          # scalar accB

    inc %r9
    jmp .Lscalar_loop

.Ldone_inner:
    # Reduce vector accumulator A
    vextractf128 $1, %ymm2, %xmm8
    vaddpd %xmm8, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm9
    vaddsd %xmm9, %xmm2, %xmm2
    vaddsd %xmm6, %xmm2, %xmm2   # dotA

    # Reduce vector accumulator B
    vextractf128 $1, %ymm3, %xmm8
    vaddpd %xmm8, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm9
    vaddsd %xmm9, %xmm3, %xmm3
    vaddsd %xmm7, %xmm3, %xmm3   # dotB

    # tmp[i] = dotA
    movsd %xmm2, (%r15)

    # y[i] = alpha * dotA + beta * dotB
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rbx)

    # Advance pointers
    add %rsi, %r13       # A += row_size
    add %rsi, %r14       # B += row_size
    add $8, %r15         # tmp++
    add $8, %rbx         # y++

    inc %rcx
    jmp .Lrow_loop

.Lend:
    vzeroupper

    # Restore callee-saved XMMs
    movupd (%rsp), %xmm6
    movupd 16(%rsp), %xmm7
    movupd 32(%rsp), %xmm8
    movupd 48(%rsp), %xmm9
    add $64, %rsp

    # Restore callee-saved GPRs
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv
