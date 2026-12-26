.globl jacobi1d

.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Check if n <= 2 (no interior points)
    cmpq $2, %rsi
    jle .Lreturn

    # Save original arguments in callee-saved registers
    movq %rdi, %r15          # tsteps
    movq %rsi, %r14          # n
    movq %rdx, %r13          # A
    movq %rcx, %r12          # B

    # Compute inner_count = n - 2
    movq %r14, %r11
    subq $2, %r11            # r11 = inner_count

    # Compute number of full vector iterations (4 doubles each)
    movq %r11, %r10
    shrq $2, %r10            # r10 = vec_count = inner_count / 4

    # Compute remainder (0-3)
    movq %r11, %r9
    andq $3, %r9             # r9 = rem = inner_count % 4

    # Precompute 1/3.0 in xmm0
    movsd .Lthirds(%rip), %xmm0
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1       # xmm1 = 1.0 / 3.0

    # Broadcast to ymm2 for vector operations
    vbroadcastsd %xmm1, %ymm2

    # Outer loop counter
    xorl %ebx, %ebx

.Louter_loop:
    cmpq %r15, %rbx
    jge .Ldone

    # Pass 1: Compute B[1..n-2] from A[0..n-1]
    # Vectorized portion
    testq %r10, %r10
    jz .Lpass1_scalar_start

    # Use rdx = A (source), rcx = B (dest)
    # Use r11 = vector loop counter, rdi = offset
    movq %r10, %r11
    xorl %edi, %edi

.Lpass1_vec_loop:
    # Load three consecutive A vectors (unaligned)
    vmovupd (%r13,%rdi,8), %ymm3    # A[i-1..i+2]
    vmovupd 8(%r13,%rdi,8), %ymm4   # A[i..i+3]
    vmovupd 16(%r13,%rdi,8), %ymm5  # A[i+1..i+4]

    # Add them
    vaddpd %ymm4, %ymm3, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6

    # Multiply by 1/3
    vmulpd %ymm2, %ymm6, %ymm6

    # Store to B
    vmovupd %ymm6, (%r12,%rdi,8)

    # Advance offset by 4 doubles (32 bytes)
    addq $4, %rdi
    decq %r11
    jnz .Lpass1_vec_loop

.Lpass1_scalar_start:
    # Scalar tail for pass 1
    testq %r9, %r9
    jz .Lpass2_start

    # Calculate starting index for tail: 1 + vec_count*4
    movq %r10, %r11
    shlq $2, %r11
    incq %r11                # r11 = i = vec_count*4 + 1

    # Tail loop counter
    movq %r9, %rdi

.Lpass1_scalar_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq %r11, %r8
    decq %r8                 # r8 = i-1
    movsd (%r13,%r8,8), %xmm3    # A[i-1]
    movsd (%r13,%r11,8), %xmm4   # A[i]
    movsd 8(%r13,%r8,8), %xmm5   # A[i+1]
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%r12,%r11,8)   # B[i]

    incq %r11
    decq %rdi
    jnz .Lpass1_scalar_loop

.Lpass2_start:
    # Pass 2: Compute A[1..n-2] from B[0..n-1]
    # Vectorized portion
    testq %r10, %r10
    jz .Lpass2_scalar_start

    # Use r13 = B (source), r12 = A (dest) - we can swap these
    movq %r13, %r8           # save original A
    movq %r12, %r13          # r13 now = B (source)
    movq %r8, %r12           # r12 now = A (dest)

    movq %r10, %r11
    xorl %edi, %edi

.Lpass2_vec_loop:
    vmovupd (%r13,%rdi,8), %ymm3    # B[i-1..i+2]
    vmovupd 8(%r13,%rdi,8), %ymm4   # B[i..i+3]
    vmovupd 16(%r13,%rdi,8), %ymm5  # B[i+1..i+4]

    vaddpd %ymm4, %ymm3, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm2, %ymm6, %ymm6

    vmovupd %ymm6, (%r12,%rdi,8)

    addq $4, %rdi
    decq %r11
    jnz .Lpass2_vec_loop

    # Restore original pointers
    movq %r13, %r8           # save B
    movq %r12, %r13          # r13 = A (original)
    movq %r8, %r12           # r12 = B (original)

.Lpass2_scalar_start:
    testq %r9, %r9
    jz .Louter_continue

    movq %r10, %r11
    shlq $2, %r11
    incq %r11                # i = vec_count*4 + 1

    movq %r9, %rdi

    # For scalar pass 2, we read from B (r12) and write to A (r13)
    # We need to use the original pointers again
    movq %r13, %r8           # save original A
    movq %r12, %r13          # r13 = B (source)
    movq %r8, %r12           # r12 = A (dest)

.Lpass2_scalar_loop:
    movq %r11, %r8
    decq %r8                 # i-1
    movsd (%r13,%r8,8), %xmm3    # B[i-1]
    movsd (%r13,%r11,8), %xmm4   # B[i]
    movsd 8(%r13,%r8,8), %xmm5   # B[i+1]
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%r12,%r11,8)   # A[i]

    incq %r11
    decq %rdi
    jnz .Lpass2_scalar_loop

    # Restore original pointers
    movq %r13, %r8           # save B
    movq %r12, %r13          # r13 = A (original)
    movq %r8, %r12           # r12 = B (original)

.Louter_continue:
    incq %rbx
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Lreturn:
    # Restore registers and return for n <= 2
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.Lthirds:
    .double 3.0
.Lone:
    .double 1.0
