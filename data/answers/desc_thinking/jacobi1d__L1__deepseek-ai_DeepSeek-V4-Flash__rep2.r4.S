    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq %rdi, %r12    # r12 = tsteps
    movq %rsi, %r13    # r13 = n
    movq %rdx, %r14    # r14 = A
    movq %rcx, %r15    # r15 = B

    # If tsteps < 1 or n < 3, return
    cmpq $1, %r12
    jl .Ldone
    cmpq $3, %r13
    jl .Ldone

.Louter:
    # ---- First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
    movq $1, %rbx
.Lb_loop:
    movq %r13, %rax
    subq $2, %rax        # rax = n-2
    cmpq %rax, %rbx
    jg .La_pass

    leaq (%r14,%rbx,8), %rax   # &A[i]
    movsd -8(%rax), %xmm0      # A[i-1]
    movsd (%rax), %xmm1        # A[i]
    movsd 8(%rax), %xmm2       # A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd .Lthree(%rip), %xmm0

    leaq (%r15,%rbx,8), %rax   # &B[i]
    movsd %xmm0, (%rax)

    incq %rbx
    jmp .Lb_loop

.La_pass:
    # ---- Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
    movq $1, %rbx
.La_loop:
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %rbx
    jg .Lnext_tstep

    leaq (%r15,%rbx,8), %rax   # &B[i]
    movsd -8(%rax), %xmm0      # B[i-1]
    movsd (%rax), %xmm1        # B[i]
    movsd 8(%rax), %xmm2       # B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd .Lthree(%rip), %xmm0

    leaq (%r14,%rbx,8), %rax   # &A[i]
    movsd %xmm0, (%rax)

    incq %rbx
    jmp .La_loop

.Lnext_tstep:
    decq %r12
    jnz .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Lend_jacobi1d:
    .section .rodata
    .align 8
.Lthree:
    .double 3.0
    .size jacobi1d, .Lend_jacobi1d - jacobi1d
