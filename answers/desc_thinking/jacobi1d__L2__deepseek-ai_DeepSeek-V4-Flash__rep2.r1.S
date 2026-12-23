# jacobi1d.S
# void jacobi1d(long tsteps, long n, double *A, double *B)
# Run tsteps iterations of a 3-point Jacobi stencil on A and B.

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters
    movq %rdi, %r12        # tsteps
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # Constants
    movsd .L_third(%rip), %xmm5   # 1.0/3.0

    # Precompute loop count for interior points (n-2)
    leaq -2(%r13), %rbx     # count = n-2

    # Main iteration loop
    xorl %ebp, %ebp         # t = 0
.Ltloop:
    cmpq %r12, %rbp
    jge .Ldone

    # ---- Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2 ----
    movq $1, %rax           # i = 1

.Lb_inner:
    cmpq %rbx, %rax
    jg .Lb_done

    movq %rax, %r11
    movsd (%r14,%r11,8), %xmm0   # A[i]
    addsd -8(%r14,%r11,8), %xmm0  # A[i-1]
    addsd 8(%r14,%r11,8), %xmm0   # A[i+1]
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%r15,%r11,8)    # B[i]

    incq %rax
    jmp .Lb_inner

.Lb_done:

    # ---- Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2 ----
    movq $1, %rax

.La_inner:
    cmpq %rbx, %rax
    jg .La_done

    movq %rax, %r11
    movsd (%r15,%r11,8), %xmm0    # B[i]
    addsd -8(%r15,%r11,8), %xmm0  # B[i-1]
    addsd 8(%r15,%r11,8), %xmm0   # B[i+1]
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%r14,%r11,8)    # A[i]

    incq %rax
    jmp .La_inner

.La_done:

    incq %rbp
    jmp .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.L_third:
    .double 0.3333333333333333

.section .text
.Lsize_end:
    .size jacobi1d, .Lsize_end-jacobi1d
