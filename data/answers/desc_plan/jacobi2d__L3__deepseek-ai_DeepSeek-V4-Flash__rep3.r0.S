    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Constants
    .section .rodata
    .align 32
const_0p2:
    .double 0.2, 0.2, 0.2, 0.2

    .text

jacobi2d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Move arguments to callee-saved registers
    movq %rdi, %r12        # r12 = tsteps (loop counter)
    movq %rsi, %rbx        # rbx = n
    movq %rdx, %r13        # r13 = A
    movq %rcx, %r14        # r14 = B

    # Compute row stride in bytes: n * 8
    leaq (%rbx,%rbx,8), %r15   # r15 = n * 8 (shift left 1, add, shift left 3)
    # Actually, need: n * 8 = n << 3
    movq %rbx, %r15
    shlq $3, %r15              # r15 = n * 8 (row stride in bytes)

    # Check if n < 3 or tsteps == 0
    cmpq $3, %rbx
    jl .Ldone                  # if n < 3, nothing to do
    testq %r12, %r12
    jle .Ldone                 # if tsteps <= 0, nothing to do

    # Load 0.2 constant into ymm0 (broadcast)
    vbroadcastsd const_0p2(%rip), %ymm0

    # Outer loop over tsteps
    xorq %rbp, %rbp           # rbp = t counter (0)
.Louter_loop:
    cmpq %r12, %rbp
    jge .Ldone                # if t >= tsteps, done

    # Pass 1: A -> B
    movq $1, %r8              # r8 = row index i = 1
.Lrow_loop_B:
    # Check if i >= n-1
    movq %rbx, %rax
    subq $1, %rax             # rax = n-1
    cmpq %rax, %r8
    jge .Lpass2               # if i >= n-1, go to pass 2

    # Compute row start addresses
    # A row i = A + i*n*8 = A + i * r15
    movq %r13, %r9            # r9 = A base
    movq %r8, %rax
    imulq %r15, %rax          # rax = i * row_stride
    addq %rax, %r9            # r9 = &A[i][0]

    # B row i = B + i*n*8
    movq %r14, %r10            # r10 = B base
    addq %rax, %r10            # r10 = &B[i][0]

    # Vector part: j from 1 to n-2, step 4
    movq $1, %rcx             # rcx = column index j = 1
    movq %rbx, %rax
    subq $2, %rax             # rax = n-2 (last interior column)

.Lvector_loop_B:
    # Check if j+3 <= n-2
    leaq 3(%rcx), %rdx        # rdx = j+3
    cmpq %rax, %rdx
    jg .Lscalar_tail_B        # if j+3 > n-2, exit vector loop

    # Load A[i][j] (4 consecutive elements)
    movq %r9, %rsi            # rsi = &A[i][j] (base + j*8)
    leaq (%rcx,%rcx,8), %rdi  # rdi = j*8 (since 8*rcx)
    # Actually, leaq (%rcx,%rcx,8) gives 9*rcx which is wrong.
    # Need: j*8 = rcx * 8
    shlq $3, %rcx             # rcx = j*8 (temporarily)
    addq %rcx, %rsi           # rsi = &A[i][j]
    shrq $3, %rcx             # restore rcx = j

    vmovupd (%rsi), %ymm1     # ymm1 = A[i][j..j+3]

    # Load A[i][j-1] (left neighbors)
    subq $8, %rsi             # rsi = &A[i][j-1]
    vmovupd (%rsi), %ymm2     # ymm2 = A[i][j-1..j+2]
    addq $8, %rsi             # restore rsi

    # Load A[i][j+1] (right neighbors)
    addq $8, %rsi             # rsi = &A[i][j+1]
    vmovupd (%rsi), %ymm3     # ymm3 = A[i][j+1..j+4]
    subq $8, %rsi             # restore rsi

    # Load A[i-1][j] (up neighbors)
    movq %r9, %r11            # r11 = &A[i][j]
    addq $0, %r11             # (already correct)
    subq %r15, %r11           # r11 = &A[i-1][j]
    vmovupd (%r11), %ymm4     # ymm4 = A[i-1][j..j+3]

    # Load A[i+1][j] (down neighbors)
    movq %r9, %r11            # r11 = &A[i][j]
    addq %r15, %r11           # r11 = &A[i+1][j]
    vmovupd (%r11), %ymm5     # ymm5 = A[i+1][j..j+3]

    # Sum all five vectors
    vaddpd %ymm2, %ymm1, %ymm6    # ymm6 = center + left
    vaddpd %ymm3, %ymm6, %ymm6    # ymm6 = center + left + right
    vaddpd %ymm4, %ymm6, %ymm6    # ymm6 = center + left + right + up
    vaddpd %ymm5, %ymm6, %ymm6    # ymm6 = center + left + right + up + down

    # Multiply by 0.2
    vmulpd %ymm0, %ymm6, %ymm6

    # Store result to B[i][j]
    movq %r10, %rsi            # rsi = &B[i][j]
    shlq $3, %rcx              # rcx = j*8
    addq %rcx, %rsi            # rsi = &B[i][j]
    shrq $3, %rcx              # restore rcx = j
    vmovupd %ymm6, (%rsi)      # store 4 elements

    # Advance j by 4
    addq $4, %rcx
    jmp .Lvector_loop_B

.Lscalar_tail_B:
    # Scalar loop for remaining j (1 to n-2 after vector part)
    cmpq %rax, %rcx
    jg .Lnext_row_B            # if j > n-2, row done

.Lscalar_elem_B:
    # Process single element A[i][j] and write to B[i][j]
    movq %r9, %rsi            # rsi = &A[i][j] (base + j*8)
    shlq $3, %rcx             # rcx = j*8
    addq %rcx, %rsi           # rsi = &A[i][j]
    shrq $3, %rcx             # restore rcx = j

    # Load center
    movsd (%rsi), %xmm1       # xmm1 = A[i][j]

    # Load left
    subq $8, %rsi
    movsd (%rsi), %xmm2       # xmm2 = A[i][j-1]
    addq $8, %rsi

    # Load right
    addq $8, %rsi
    movsd (%rsi), %xmm3       # xmm3 = A[i][j+1]
    subq $8, %rsi

    # Load up
    movq %r9, %r11            # r11 = &A[i][j]
    subq %r15, %r11           # r11 = &A[i-1][j]
    movsd (%r11), %xmm4       # xmm4 = A[i-1][j]

    # Load down
    addq %r15, %r11           # r11 = &A[i+1][j]
    movsd (%r11), %xmm5       # xmm5 = A[i+1][j]

    # Sum
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1

    # Multiply by 0.2 (using scalar constant)
    mulsd const_0p2(%rip), %xmm1

    # Store to B[i][j]
    movq %r10, %rsi            # rsi = &B[i][j]
    shlq $3, %rcx             # rcx = j*8
    addq %rcx, %rsi           # rsi = &B[i][j]
    shrq $3, %rcx             # restore rcx = j
    movsd %xmm1, (%rsi)

    # Increment j
    addq $1, %rcx
    cmpq %rax, %rcx
    jle .Lscalar_elem_B

.Lnext_row_B:
    # Increment row index
    addq $1, %r8
    jmp .Lrow_loop_B

.Lpass2:
    # Pass 2: B -> A (same structure, swap A and B)
    movq $1, %r8              # r8 = row index i = 1
.Lrow_loop_A:
    movq %rbx, %rax
    subq $1, %rax             # rax = n-1
    cmpq %rax, %r8
    jge .Lnext_t              # if i >= n-1, go to next tstep

    # Compute row start addresses
    movq %r14, %r9            # r9 = B base
    movq %r8, %rax
    imulq %r15, %rax          # rax = i * row_stride
    addq %rax, %r9            # r9 = &B[i][0]

    movq %r13, %r10            # r10 = A base
    addq %rax, %r10            # r10 = &A[i][0]

    # Vector part
    movq $1, %rcx             # rcx = j = 1
    movq %rbx, %rax
    subq $2, %rax             # rax = n-2

.Lvector_loop_A:
    leaq 3(%rcx), %rdx
    cmpq %rax, %rdx
    jg .Lscalar_tail_A

    # Load B[i][j]
    movq %r9, %rsi
    shlq $3, %rcx
    addq %rcx, %rsi
    shrq $3, %rcx
    vmovupd (%rsi), %ymm1

    # Load B[i][j-1]
    subq $8, %rsi
    vmovupd (%rsi), %ymm2
    addq $8, %rsi

    # Load B[i][j+1]
    addq $8, %rsi
    vmovupd (%rsi), %ymm3
    subq $8, %rsi

    # Load B[i-1][j]
    movq %r9, %r11
    subq %r15, %r11
    vmovupd (%r11), %ymm4

    # Load B[i+1][j]
    movq %r9, %r11
    addq %r15, %r11
    vmovupd (%r11), %ymm5

    vaddpd %ymm2, %ymm1, %ymm6
    vaddpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm0, %ymm6, %ymm6

    # Store to A[i][j]
    movq %r10, %rsi
    shlq $3, %rcx
    addq %rcx, %rsi
    shrq $3, %rcx
    vmovupd %ymm6, (%rsi)

    addq $4, %rcx
    jmp .Lvector_loop_A

.Lscalar_tail_A:
    cmpq %rax, %rcx
    jg .Lnext_row_A

.Lscalar_elem_A:
    movq %r9, %rsi
    shlq $3, %rcx
    addq %rcx, %rsi
    shrq $3, %rcx
    movsd (%rsi), %xmm1
    subq $8, %rsi
    movsd (%rsi), %xmm2
    addq $8, %rsi
    addq $8, %rsi
    movsd (%rsi), %xmm3
    subq $8, %rsi
    movq %r9, %r11
    subq %r15, %r11
    movsd (%r11), %xmm4
    addq %r15, %r11
    movsd (%r11), %xmm5
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd const_0p2(%rip), %xmm1
    movq %r10, %rsi
    shlq $3, %rcx
    addq %rcx, %rsi
    shrq $3, %rcx
    movsd %xmm1, (%rsi)
    addq $1, %rcx
    cmpq %rax, %rcx
    jle .Lscalar_elem_A

.Lnext_row_A:
    addq $1, %r8
    jmp .Lrow_loop_A

.Lnext_t:
    incq %rbp
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size jacobi2d, .-jacobi2d
