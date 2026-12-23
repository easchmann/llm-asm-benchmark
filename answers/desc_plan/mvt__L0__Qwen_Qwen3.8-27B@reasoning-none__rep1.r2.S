	.section .text
	.globl mvt
	.type mvt, @function

mvt:
    # Arguments (System V ABI):
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Setup:
    # %rbx = n
    # %r12 = x1
    # %r13 = x2
    # %r14 = y_1
    # %r15 = y_2
    # %r11 = A (caller-saved, but we only use it briefly)
    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13
    movq %rcx, %r14
    movq %r8,  %r15
    movq %r9,  %r11

    # --- First loop: x1[i] += dot(row i of A, y_1) ---
    xorl %eax, %eax          # i = 0
.Lfirst_loop:
    cmpq %rbx, %rax
    jge .Lfirst_loop_end

    # Compute row base: A + i*n*8
    movq %rbx, %r8
    imulq %rax, %r8
    shlq $3, %r8
    leaq (%r11, %r8), %r8    # %r8 = &A[i*n]

    # Vectorized dot product of row i (contiguous) and y_1 (contiguous)
    vzeroall %ymm0

    # j from 0 to n-1 in steps of 4
    xorl %ecx, %ecx          # j = 0
    # Number of 4-wide vectors: n / 4
    movq %rbx, %r10
    shrq $2, %r10            # %r10 = n / 4
    # Remaining: n % 4
    movq %rbx, %r9
    andq $3, %r9             # %r9 = n % 4

    .Lfirst_inner_vec:
    testq %r10, %r10
    jle .Lfirst_inner_tail

    # Load 4 doubles from A row: %r8 + j*32
    # leaq with 32-byte scale not possible, so use: leaq (%r8, %rcx, 4), %rdx then shift
    # Actually, %rcx is in elements (j), we need j*32 bytes.
    # Since 32 = 4*8, and scale factors are 1,2,4,8, we can do:
    # leaq (%r8, %rcx, 8), %rdx gives j*8, then we need *4 more.
    # Simpler: movq %rcx, %rdx; shlq $5, %rdx; leaq (%r8, %rdx), %rdx
    # Or: since we step by 4 elements (32 bytes), we can keep a pointer.
    # Let's use a separate register for the A pointer and increment by 32.
    # But we already have %r8 as base. Let's use %rdx as offset.
    movq %rcx, %rdx
    shlq $5, %rdx            # j * 32
    leaq (%r8, %rdx), %rdx
    vmovupd (%rdx), %ymm1    # 4 A values

    # Load 4 doubles from y_1: %r14 + j*32
    movq %rcx, %rdx
    shlq $5, %rdx            # j * 32
    leaq (%r14, %rdx), %rdx
    vmovupd (%rdx), %ymm2    # 4 y_1 values

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rcx
    decq %r10
    jmp .Lfirst_inner_vec

.Lfirst_inner_tail:
    # Handle remaining r9 elements (0 to 3)
    testq %r9, %r9
    je .Lfirst_reduce
    # %rcx = number of elements processed so far (multiple of 4)
    # Remaining: r9 elements starting at j = %rcx
    # We'll add scalar products to %xmm0 after reduction.

.Lfirst_reduce:
    # Reduce %ymm0 to scalar
    # %ymm0 = [s0, s1, s2, s3]
    # Get upper 128 bits: [s2, s3]
    vextractf128 $1, %ymm0, %xmm1
    # Get lower 128 bits: [s0, s1]
    vmovdqu %xmm0, %xmm0    # Just copy low 128 to xmm0 (already there, but for clarity)
    # Actually, %xmm0 already holds the low 128 bits of %ymm0.
    # %xmm0 = [s0, s1, s0, s1] (but we only care about first two)
    # %xmm1 = [s2, s3, s2, s3]
    # Add: [s0+s2, s1+s3]
    vaddpd %xmm1, %xmm0, %xmm0
    # Now %xmm0 = [s0+s2, s1+s3, ?, ?]
    # Reduce: (s0+s2) + (s1+s3)
    # Use movhlps to get [s1+s3] into a temp
    movhlps %xmm0, %xmm1     # %xmm1 = [s1+s3, s1+s3, ?, ?]
    vaddsd %xmm1, %xmm0, %xmm0   # %xmm0 = total sum

    # Now handle the tail (r9 elements)
    testq %r9, %r9
    je .Lfirst_add_to_x1

    # %rcx = current j (multiple of 4), %r9 = number of remaining elements
    xorl %edx, %edx            # k = 0
.Lfirst_tail_loop:
    cmpq %r9, %rdx
    jge .Lfirst_add_to_x1
    # j = %rcx + %rdx
    movq %rcx, %rsi
    addq %rdx, %rsi            # %rsi = j
    shlq $3, %rsi              # %rsi = j*8
    # A_val
    leaq (%r8, %rsi), %rsi
    movsd (%rsi), %xmm1
    # y_val
    leaq (%r14, %rsi), %rsi
    movsd (%rsi), %xmm2
    vmulpd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq $1, %rdx
    cmpq %r9, %rdx
    jl .Lfirst_tail_loop

.Lfirst_add_to_x1:
    # Add to x1[i]: %r12 + i*8
    movq %rax, %rdx
    shlq $3, %rdx
    leaq (%r12, %rdx), %rdx
    movsd (%rdx), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%rdx)

    incq %rax
    jmp .Lfirst_loop
.Lfirst_loop_end:

    # --- Second loop: x2[i] += dot(column i of A, y_2) ---
    xorl %eax, %eax            # i = 0
.Lsecond_loop:
    cmpq %rbx, %rax
    jge .Lsecond_loop_end

    # i = %rax
    # Column i: A[j*n + i] for j=0..n-1
    # Address = A + (j*n + i)*8 = A + i*8 + j*(n*8)
    # base = A + i*8
    # stride = n*8
    movq %rax, %r8
    shlq $3, %r8
    leaq (%r11, %r8), %r8     # %r8 = A + i*8 (base address for column i)
    movq %rbx, %r10
    shlq $3, %r10              # %r10 = n*8 (stride)

    # Scalar dot product of column i and y_2
    vzeroall %xmm0             # accumulator for dot product
    xorl %ecx, %ecx            # j = 0

.Lsecond_inner:
    cmpq %rbx, %rcx
    jge .Lsecond_inner_end

    # j = %rcx
    # Address = %r8 + j * stride
    movq %rcx, %rdx
    imulq %r10, %rdx           # j * stride
    leaq (%r8, %rdx), %rdx    # %rdx = &A[j*n+i]
    movsd (%rdx), %xmm1        # Load A[j*n+i]

    # y_2[j] = %r15 + j*8
    movq %rcx, %rdx
    shlq $3, %rdx
    leaq (%r15, %rdx), %rdx
    movsd (%rdx), %xmm2        # Load y_2[j]

    vmulpd %xmm2, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    incq %rcx
    jmp .Lsecond_inner
.Lsecond_inner_end:

    # Add to x2[i]: %r13 + i*8
    movq %rax, %rdx
    shlq $3, %rdx
    leaq (%r13, %rdx), %rdx
    movsd (%rdx), %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%rdx)

    incq %rax
    jmp .Lsecond_loop
.Lsecond_loop_end:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

	.size mvt, .-mvt
