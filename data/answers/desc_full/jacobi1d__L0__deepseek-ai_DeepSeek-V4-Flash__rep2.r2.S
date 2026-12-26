.globl jacobi1d
.type jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

.text
.align 16
jacobi1d:
    // Save callee-saved registers per System V ABI
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // tsteps in r12, n in r13
    movq %rdi, %r12          // tsteps
    movq %rsi, %r13          // n
    movq %rdx, %r14          // A
    movq %rcx, %r15          // B

    // Load 1/3 for scaling
    movsd .L_third(%rip), %xmm7

    // Loop over tsteps
    xorl %ebx, %ebx          // t = 0
.Lt_loop:
    cmpq %r12, %rbx
    jge .Ldone

    // First update: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    // i from 1 to n-2 (inclusive)
    movq $1, %rcx            // i = 1
    // Compute n-2 once for loop bounds
    leaq -2(%r13), %rax      // n-2
.Lb_loop:
    cmpq %rax, %rcx
    jg .Lb_done

    // Load A[i-1], A[i], A[i+1]
    movsd -8(%r14, %rcx, 8), %xmm0   // A[i-1]
    addsd (%r14, %rcx, 8), %xmm0     // + A[i]
    addsd 8(%r14, %rcx, 8), %xmm0    // + A[i+1]
    mulsd %xmm7, %xmm0               // * (1/3)
    movsd %xmm0, (%r15, %rcx, 8)     // B[i] = result

    incq %rcx
    jmp .Lb_loop
.Lb_done:

    // Second update: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq $1, %rcx            // i = 1
.La_loop:
    cmpq %rax, %rcx
    jg .La_done

    movsd -8(%r15, %rcx, 8), %xmm0   // B[i-1]
    addsd (%r15, %rcx, 8), %xmm0     // + B[i]
    addsd 8(%r15, %rcx, 8), %xmm0    // + B[i+1]
    mulsd %xmm7, %xmm0               // * (1/3)
    movsd %xmm0, (%r14, %rcx, 8)     // A[i] = result

    incq %rcx
    jmp .La_loop
.La_done:

    incq %rbx
    jmp .Lt_loop

.Ldone:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.L_third:
    .double 0.33333333333333333333
.size jacobi1d, .-jacobi1d
