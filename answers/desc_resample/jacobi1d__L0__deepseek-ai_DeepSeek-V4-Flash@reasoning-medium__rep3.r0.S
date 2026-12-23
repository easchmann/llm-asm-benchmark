/* jacobi1d implementation */
.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    // Move arguments to callee-saved? none needed, use caller-saved.
    movq %rdi, %r8    // tsteps
    movq %rsi, %r9    // n
    movq %rdx, %r10   // A
    movq %rcx, %r11   // B

    // limit = n - 1
    leaq -1(%r9), %rdx

    // constant 1/3.0
    movsd .LC0(%rip), %xmm2

    // If tsteps == 0, return
    testq %r8, %r8
    jz .done

.Louter:
    // First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq $1, %rax           // i = 1
.LB1:
    movsd -8(%r10,%rax,8), %xmm0    // A[i-1]
    addsd (%r10,%rax,8), %xmm0      // + A[i]
    addsd 8(%r10,%rax,8), %xmm0     // + A[i+1]
    mulsd %xmm2, %xmm0              // * (1/3)
    movsd %xmm0, (%r11,%rax,8)      // B[i] = result
    incq %rax
    cmpq %rdx, %rax
    jl .LB1

    // Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq $1, %rax
.LB2:
    movsd -8(%r11,%rax,8), %xmm0    // B[i-1]
    addsd (%r11,%rax,8), %xmm0      // + B[i]
    addsd 8(%r11,%rax,8), %xmm0     // + B[i+1]
    mulsd %xmm2, %xmm0              // * (1/3)
    movsd %xmm0, (%r10,%rax,8)      // A[i] = result
    incq %rax
    cmpq %rdx, %rax
    jl .LB2

    decq %r8
    jnz .Louter

.done:
    ret

.section .rodata
.align 8
.LC0:
    .double 0.3333333333333333
.section .note.GNU-stack,"",@progbits
