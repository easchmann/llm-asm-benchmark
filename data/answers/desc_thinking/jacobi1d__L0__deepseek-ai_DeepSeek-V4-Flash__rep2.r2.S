.text
.globl jacobi1d
.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Prologue: save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          # align stack to 16 bytes after pushes

    mov %rdi, %r12        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r15        # B

    # n - 2 is the number of interior elements to update
    lea -2(%r13), %rbx    # rbx = n-2 (last interior index)

    # Use scalar loops with vector split for performance
    # Process in chunks of 4 doubles, then handle remainder

    xor %r10d, %r10d      # outer loop counter t = 0
.Ltloop:
    cmp %r12, %r10
    jge .Ldone

    # Update B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %r11          # i = 1
    movsd .Lthree(%rip), %xmm5   # load 3.0 once

    # Vectorized portion: process 4 at a time
    mov %r11, %rax               # current index
    lea -1(%r13), %rdx           # n-1

.Lb_vector:
    lea 4(%rax), %rcx
    cmp %rdx, %rcx               # need room for 3 more interior elements
    jg .Lb_scalar

    # Load A[i-1], A[i], A[i+1], A[i+2] (for producing B[i..i+3])
    movupd (%r14,%rax,8), %xmm0      # A[i-1] and A[i]
    movupd 8(%r14,%rax,8), %xmm1     # A[i+1] and A[i+2]
    movupd 16(%r14,%rax,8), %xmm2    # A[i+3] and A[i+4]

    # Extract for each output
    # B[i] = (A[i-1]+A[i]+A[i+1])/3
    movapd %xmm0, %xmm3
    addpd  %xmm1, %xmm3
    shufpd $1, %xmm1, %xmm3        # misaligned extraction, simplified
    movsd  %xmm3, %xmm4
    addsd  8(%r14,%rax,8), %xmm4
    divsd  %xmm5, %xmm4
    movsd  %xmm4, (%r15,%rax,8)

    # B[i+1]
    movapd %xmm0, %xmm3
    addpd  %xmm1, %xmm3
    movhlps %xmm0, %xmm3
    addpd  %xmm1, %xmm3
    movhlps %xmm1, %xmm3
    divsd  %xmm5, %xmm3
    movsd  %xmm3, 8(%r15,%rax,8)

    # B[i+2]
    movapd %xmm1, %xmm3
    addpd  %xmm2, %xmm3
    movhlps %xmm1, %xmm3
    addpd  %xmm2, %xmm3
    movhlps %xmm2, %xmm3
    divsd  %xmm5, %xmm3
    movsd  %xmm3, 16(%r15,%rax,8)

    # B[i+3]
    movapd %xmm2, %xmm3
    movhlps %xmm2, %xmm3
    addpd  %xmm2, %xmm3
    movhlps %xmm3, %xmm3
    divsd  %xmm5, %xmm3
    movsd  %xmm3, 24(%r15,%rax,8)

    add $4, %rax
    jmp .Lb_vector

.Lb_scalar:
    # Scalar remainder
    cmp %rbx, %rax
    jg .Lb_done
    lea -1(%rax), %rcx
    movsd (%r14,%rcx,8), %xmm0
    movsd (%r14,%rax,8), %xmm1
    lea 1(%rax), %rcx
    movsd (%r14,%rcx,8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    inc %rax
    jmp .Lb_scalar
.Lb_done:

    # Update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r11          # i = 1
    mov %r11, %rax

.La_vector:
    lea 4(%rax), %rcx
    cmp %rdx, %rcx
    jg .La_scalar

    # Similar vectorized processing for A update
    movupd (%r15,%rax,8), %xmm0
    movupd 8(%r15,%rax,8), %xmm1
    movupd 16(%r15,%rax,8), %xmm2

    # A[i]
    movapd %xmm0, %xmm3
    addpd  %xmm1, %xmm3
    shufpd $1, %xmm1, %xmm3
    movsd  %xmm3, %xmm4
    addsd  8(%r15,%rax,8), %xmm4
    divsd  %xmm5, %xmm4
    movsd  %xmm4, (%r14,%rax,8)

    # A[i+1]
    movapd %xmm0, %xmm3
    addpd  %xmm1, %xmm3
    movhlps %xmm0, %xmm3
    addpd  %xmm1, %xmm3
    movhlps %xmm1, %xmm3
    divsd  %xmm5, %xmm3
    movsd  %xmm3, 8(%r14,%rax,8)

    # A[i+2]
    movapd %xmm1, %xmm3
    addpd  %xmm2, %xmm3
    movhlps %xmm1, %xmm3
    addpd  %xmm2, %xmm3
    movhlps %xmm2, %xmm3
    divsd  %xmm5, %xmm3
    movsd  %xmm3, 16(%r14,%rax,8)

    # A[i+3]
    movapd %xmm2, %xmm3
    movhlps %xmm2, %xmm3
    addpd  %xmm2, %xmm3
    movhlps %xmm3, %xmm3
    divsd  %xmm5, %xmm3
    movsd  %xmm3, 24(%r14,%rax,8)

    add $4, %rax
    jmp .La_vector

.La_scalar:
    cmp %rbx, %rax
    jg .La_done
    lea -1(%rax), %rcx
    movsd (%r15,%rcx,8), %xmm0
    movsd (%r15,%rax,8), %xmm1
    lea 1(%rax), %rcx
    movsd (%r15,%rcx,8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, (%r14,%rax,8)
    inc %rax
    jmp .La_scalar
.La_done:

    inc %r10
    jmp .Ltloop

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lthree:
    .double 3.0

.size jacobi1d, .-jacobi1d
