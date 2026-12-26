.text
.globl jacobi2d
.type jacobi2d, @function

.section .rodata
.Lconst_0_2:
    .double 0.2

.text
# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi2d:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B

    movsd .Lconst_0_2(%rip), %xmm0   # xmm0 = 0.2
    lea -1(%r13), %r11    # r11 = n - 1 (loop bound: index < n-1)
    mov %r13, %r10
    sal $3, %r10           # r10 = n * 8 (row stride in bytes)

.outer:
    # ===== Pass 1: A -> B =====
    # Row pointers for i = 1:
    #   rax = &A[0]          (row i-1 = 0)
    #   rcx = &A[n]          (row i   = 1)
    #   rdx = &A[2n]         (row i+1 = 2)
    #   rsi = &B[n]          (dest row i = 1)
    mov %r14, %rax
    lea (%r14, %r13, 8), %rcx
    lea (%rcx, %r13, 8), %rdx
    lea (%r15, %r13, 8), %rsi

    mov $1, %r8
.Lp1i:
    mov $1, %r9
.Lp1j:
    movsd  (%rcx, %r9, 8), %xmm1    # A[i*n + j]
    movsd -8(%rcx, %r9, 8), %xmm2   # A[i*n + j - 1]
    movsd  8(%rcx, %r9, 8), %xmm3   # A[i*n + j + 1]
    movsd  (%rax, %r9, 8), %xmm4    # A[(i-1)*n + j]
    movsd  (%rdx, %r9, 8), %xmm5    # A[(i+1)*n + j]
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %r9, 8)

    inc %r9
    cmp %r11, %r9
    jl  .Lp1j

    # Advance to next row: above<-center, center<-below, below+=stride
    mov %rcx, %rax
    mov %rdx, %rcx
    add %r10, %rdx
    add %r10, %rsi
    inc %r8
    cmp %r11, %r8
    jl  .Lp1i

    # ===== Pass 2: B -> A =====
    mov %r15, %rax
    lea (%r15, %r13, 8), %rcx
    lea (%rcx, %r13, 8), %rdx
    lea (%r14, %r13, 8), %rsi

    mov $1, %r8
.Lp2i:
    mov $1, %r9
.Lp2j:
    movsd  (%rcx, %r9, 8), %xmm1    # B[i*n + j]
    movsd -8(%rcx, %r9, 8), %xmm2   # B[i*n + j - 1]
    movsd  8(%rcx, %r9, 8), %xmm3   # B[i*n + j + 1]
    movsd  (%rax, %r9, 8), %xmm4    # B[(i-1)*n + j]
    movsd  (%rdx, %r9, 8), %xmm5    # B[(i+1)*n + j]
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %r9, 8)

    inc %r9
    cmp %r11, %r9
    jl  .Lp2j

    mov %rcx, %rax
    mov %rdx, %rcx
    add %r10, %rdx
    add %r10, %rsi
    inc %r8
    cmp %r11, %r8
    jl  .Lp2i

    dec %r12
    jnz .outer

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size jacobi2d, .-jacobi2d

.section .note.GNU-stack,"",@progbits
