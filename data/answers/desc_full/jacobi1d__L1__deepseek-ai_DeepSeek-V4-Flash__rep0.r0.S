.globl jacobi1d
.text

# jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# Loop over vectorized chunks of 4, handle remainder scalar

jacobi1d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # n elements, we process from 1 to n-2 inclusive.
    # Let len = n - 2   (number of elements to update)
    lea -2(%rsi), %r8           # r8 = n-2

    # Loop over tsteps
    mov %rdi, %r15              # tsteps in r15
    xor %r14, %r14              # step counter

step_loop:
    cmp %r14, %r15
    je done

    # Compute pointer offsets:
    # A[i] for i from 1 to n-2 => A+8*1 to A+8*(n-3)
    # B[i] similarly.
    # We'll do: for B update: B[i] = (A[i-1]+A[i]+A[i+1])/3
    #          for A update: A[i] = (B[i-1]+B[i]+B[i+1])/3

    # First pass: B[i] from A
    # We process i = 1 .. n-2
    # Vector: load A[i-1], A[i], A[i+1] for i in [1..n-2]
    # We can process 4 at a time with AVX2.

    mov %rdx, %rax              # A base
    mov %rcx, %rbx              # B base
    mov %r8, %r9                # len = n-2

    # Handle vector part (i from 1 to len, 4 at a time)
    xor %r10, %r10              # i = 0 (relative to start at 1)
    lea 8(%rax), %r11           # A+8 for A[1] element as base
    lea 8(%rbx), %r12           # B+8 for B[1] element as base

vector_B:
    cmp %r9, %r10
    jge scalar_B_start

    # Process 4 iterations at a time if possible
    mov %r9, %r13
    sub %r10, %r13
    cmp $4, %r13
    jl scalar_B_start

    # Load A[i-1], A[i], A[i+1] for i..i+3
    vmovupd (%r11,%r10,8), %ymm0   # A[i+0..i+3]  (i from 1)
    vmovupd -8(%r11,%r10,8), %ymm1 # A[i-1..i+2]
    vmovupd 8(%r11,%r10,8), %ymm2  # A[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    # divide by 3
    vmovapd .Lthree_vec(%rip), %ymm4
    vdivpd %ymm4, %ymm3, %ymm3

    vmovupd %ymm3, (%r12,%r10,8)   # B[i..i+3]

    add $4, %r10
    jmp vector_B

scalar_B_start:
    # scalar remainder for B
    mov %r10, %r11               # i index
    mov %rdx, %rax               # A pointer
    mov %rcx, %rbx               # B pointer
scalar_B:
    cmp %r9, %r11
    jge A_update_start
    movsd (%rax,%r11,8), %xmm0    # A[i-1]  (since i starts at 1, but we offset)
    addsd 8(%rax,%r11,8), %xmm0   # +A[i]
    addsd 16(%rax,%r11,8), %xmm0  # +A[i+1]
    movsd .Lthree(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%r11,8)    # B[i]
    inc %r11
    jmp scalar_B

A_update_start:
    # Second pass: A[i] from B
    mov %rcx, %rax               # B base
    mov %rdx, %rbx               # A base
    mov %r8, %r9                 # len

    xor %r10, %r10               # i=0 (relative to start at 1)
    lea 8(%rax), %r11            # B+8 for B[1] element as base
    lea 8(%rbx), %r12            # A+8 for A[1] element as base

vector_A:
    cmp %r9, %r10
    jge scalar_A_start

    mov %r9, %r13
    sub %r10, %r13
    cmp $4, %r13
    jl scalar_A_start

    vmovupd (%r11,%r10,8), %ymm0   # B[i..i+3]
    vmovupd -8(%r11,%r10,8), %ymm1 # B[i-1..i+2]
    vmovupd 8(%r11,%r10,8), %ymm2  # B[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovapd .Lthree_vec(%rip), %ymm4
    vdivpd %ymm4, %ymm3, %ymm3

    vmovupd %ymm3, (%r12,%r10,8)   # A[i..i+3]

    add $4, %r10
    jmp vector_A

scalar_A_start:
    mov %r10, %r11
    mov %rcx, %rax               # B
    mov %rdx, %rbx               # A
scalar_A:
    cmp %r9, %r11
    jge step_done
    movsd (%rax,%r11,8), %xmm0    # B[i-1]
    addsd 8(%rax,%r11,8), %xmm0   # +B[i]
    addsd 16(%rax,%r11,8), %xmm0  # +B[i+1]
    movsd .Lthree(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%r11,8)    # A[i]
    inc %r11
    jmp scalar_A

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
