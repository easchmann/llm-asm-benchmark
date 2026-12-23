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
    lea -2(%r13), %rbx    # rbx = n-2

    # Vectorization: process 4 doubles at a time (32 bytes)
    # We'll handle the body with AVX. For remainder, scalar loop.

    xor %r10d, %r10d      # outer loop counter t = 0
.Ltloop:
    cmp %r12, %r10
    jge .Ldone

    # Update B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # Scalar loop for simplicity and correctness (no alignment assumptions)
    # We'll do a non-vectorized version to keep it clear.
    
    mov $1, %r11          # i = 1
.Lb_inner:
    cmp %rbx, %r11
    jg .Lb_done             # if i > n-2, done
    # load A[i-1], A[i], A[i+1]
    lea -1(%r11), %rax      # i-1
    movsd (%r14,%rax,8), %xmm0
    movsd (%r14,%r11,8), %xmm1
    lea 1(%r11), %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .Lthree, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r15,%r11,8)
    inc %r11
    jmp .Lb_inner
.Lb_done:

    # Update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r11          # i = 1
.La_inner:
    cmp %rbx, %r11
    jg .La_done
    lea -1(%r11), %rax
    movsd (%r15,%rax,8), %xmm0
    movsd (%r15,%r11,8), %xmm1
    lea 1(%r11), %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .Lthree, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r14,%r11,8)
    inc %r11
    jmp .La_inner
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
