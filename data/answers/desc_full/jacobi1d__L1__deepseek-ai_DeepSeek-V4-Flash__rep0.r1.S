.globl jacobi1d
.text

# jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# Handles vectorized 4-wide with AVX2, scalar for remainder

jacobi1d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Compute len = n - 2 (number of elements to update)
    lea -2(%rsi), %r8           # r8 = n-2

    # Loop over tsteps
    xor %r14, %r14              # step counter
    mov %rdi, %r15              # tsteps

step_loop:
    cmp %r14, %r15
    je done

    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # Process i from 1 to n-2, vectorized 4-wide
    xor %r10, %r10              # relative index i (0-based offset from 1)
    mov %r8, %r9                # len

    # Vector loop for B
    cmp %r9, %r10
    jge B_scalar_start

B_vector:
    # Process 4 elements at a time if possible
    mov %r9, %r13
    sub %r10, %r13
    cmp $4, %r13
    jl B_scalar_start

    # Load A[i-1], A[i], A[i+1] for i = r10+1 .. r10+4 (relative)
    lea (%rdx,%r10,8), %rax     # A + (r10)*8 points to A[r10] (i-1)
    vmovupd (%rax), %ymm0        # A[i-1..i+2] (4 elements starting at i-1)
    vmovupd 8(%rax), %ymm1       # A[i..i+3]
    vmovupd 16(%rax), %ymm2      # A[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    # divide by 3
    vmovapd .Lthree_vec(%rip), %ymm4
    vdivpd %ymm4, %ymm3, %ymm3

    # Store to B[i..i+3], i.e., B[r10+1 .. r10+4]
    lea 8(%rcx,%r10,8), %rax    # B + (r10+1)*8
    vmovupd %ymm3, (%rax)

    add $4, %r10
    cmp %r9, %r10
    jl B_vector
    jmp B_scalar_start

B_scalar_start:
    # Scalar remainder for B (from r10 to len-1)
    mov %r10, %r11
B_scalar:
    cmp %r9, %r11
    jge A_pass_start
    # B[i] = (A[i-1] + A[i] + A[i+1])/3, where i = r11+1
    lea (%rdx,%r11,8), %rax     # A[i-1] (since i=r11+1, i-1=r11)
    movsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    addsd 16(%rax), %xmm0
    divsd .Lthree(%rip), %xmm0
    lea 8(%rcx,%r11,8), %rax    # B[i]
    movsd %xmm0, (%rax)
    inc %r11
    jmp B_scalar

A_pass_start:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    xor %r10, %r10
    mov %r8, %r9

    # Vector loop for A
    cmp %r9, %r10
    jge A_scalar_start

A_vector:
    mov %r9, %r13
    sub %r10, %r13
    cmp $4, %r13
    jl A_scalar_start

    lea (%rcx,%r10,8), %rax     # B[i-1]
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2

    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovapd .Lthree_vec(%rip), %ymm4
    vdivpd %ymm4, %ymm3, %ymm3

    lea 8(%rdx,%r10,8), %rax    # A[i]
    vmovupd %ymm3, (%rax)

    add $4, %r10
    cmp %r9, %r10
    jl A_vector
    jmp A_scalar_start

A_scalar_start:
    mov %r10, %r11
A_scalar:
    cmp %r9, %r11
    jge step_done
    lea (%rcx,%r11,8), %rax     # B[i-1]
    movsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    addsd 16(%rax), %xmm0
    divsd .Lthree(%rip), %xmm0
    lea 8(%rdx,%r11,8), %rax    # A[i]
    movsd %xmm0, (%rax)
    inc %r11
    jmp A_scalar

step_done:
    inc %r14
    jmp step_loop

done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 32
.Lthree_vec:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree:
    .double 3.0
