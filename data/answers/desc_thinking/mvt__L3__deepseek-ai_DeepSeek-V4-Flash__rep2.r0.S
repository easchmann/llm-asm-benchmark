/* mvt.S — Matrix-Vector Transpose multiply-accumulate */
.globl mvt
.type mvt, @function

.text

mvt:
    # System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbp          # n
    mov %rsi, %r12          # x1
    mov %rdx, %r13          # x2
    mov %rcx, %r14          # y_1
    mov %r8, %r15           # y_2
    mov %r9, %rbx           # A

    # Check if n == 0 (shouldn't happen: n>=1, but safe)
    test %rbp, %rbp
    jz .Ldone

    xor %eax, %eax          # row = 0

.Lrow_loop:
    # for i in 0..n-1
    mov %eax, %r10d         # i
    imul %ebp, %r10d        # i*n  (used for row start)
    mov %r10d, %r11d        # i*n

    # Initialize accumulators: s1=0.0, s2=0.0
    xorpd %xmm0, %xmm0      # sum for x1[i] += A[i][j] * y1[j]
    xorpd %xmm1, %xmm1      # sum for x2[i] += A[j][i] * y2[j]

    xor %ecx, %ecx          # j = 0

.Lcol_loop:
    # compute A[i*n + j]
    mov %r11d, %edx
    add %ecx, %edx          # idx = i*n + j
    lea (%rbx,%rdx,8), %rdx # address of A[idx]

    movsd (%rdx), %xmm2     # a = A[i*n + j]
    # For x1: a * y1[j]
    movsd (%r14,%rcx,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0

    # For x2: a * y2[j]  (transpose access)
    movsd (%r15,%rcx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm1

    inc %ecx
    cmp %ebp, %ecx
    jl .Lcol_loop

    # Add to x1[i], x2[i]
    movsd (%r12,%rax,8), %xmm5
    addsd %xmm0, %xmm5
    movsd %xmm5, (%r12,%rax,8)

    movsd (%r13,%rax,8), %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, (%r13,%rax,8)

    inc %eax
    cmp %ebp, %eax
    jl .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size mvt, .-mvt
