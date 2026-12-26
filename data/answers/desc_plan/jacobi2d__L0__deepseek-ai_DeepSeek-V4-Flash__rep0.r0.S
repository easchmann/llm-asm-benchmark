.globl jacobi2d

.text

# Constant 0.2 in double precision
.align 8
const_0p2:
    .double 0.2

.align 32
const_mask:
    .quad 0, 0, 0, 0  # Not needed, we use vector masking via bounded loops

# Function: void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments in callee-saved
    mov %rdi, %rbx          # tsteps loop counter
    mov %rsi, %r12          # n
    mov %rdx, %r13          # A base
    mov %rcx, %r14          # B base

    # Compute row stride in bytes = n * 8
    lea (%r12,%r12,4), %rax   # 5n
    lea (%rax,%rax,2), %rax   # 15n
    lea (%rax,%r12,2), %r15   # 17n? Actually simpler:
    # Let's just do: shift n left by 3 = n * 8
    shl $3, %r12              # r12 = n * 8 (row stride in bytes)

    # Load 0.2 constant into xmm/ymm
    movsd const_0p2(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm6   # ymm6 = [0.2, 0.2, 0.2, 0.2]

    # Save original n (for row comparisons) - store it in stack
    mov %rsi, -8(%rsp)        # save original n

    # Check if tsteps > 0
    test %rbx, %rbx
    jle .Ldone_outer

    # Outer loop over tsteps
.Louter_loop:
    # Phase 1: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # Use r15 = row length in bytes, r9 = upper row pointer, r10 = current row, r11 = lower row

    # Initialize row loop i=1..n-2
    mov $1, %r9              # i = 1 (row counter)
    mov %r13, %r15           # A base + 0 (pointer to row 0)
    add %r12, %r15           # A + stride (row 1)

    # For each i, we have:
    #   r15 = A + i*stride (current row)
    #   r10 = A + (i-1)*stride (upper)
    #   r11 = A + (i+1)*stride (lower)

    # Compute upper = A + 0 = r13
    mov %r13, %r10           # r10 = upper (row i-1 = row 0 initially)
    lea (%r15,%r12), %r11    # r11 = lower (row i+1 = row 2)

    # Row loop
    mov %r9, %rcx            # i = 1
    mov -8(%rsp), %rax       # original n
    sub $1, %rax             # n-1
    cmp %rax, %rcx           # if i >= n-1, done
    jge .Lphase2_start

.Lrow_loop_phase1:
    # Column loop: j=1..n-2
    # Vectorized part: j=1 forward in chunks of 4

    # Compute RHS: interior_width = n-2
    mov -8(%rsp), %rax       # n
    sub $2, %rax             # n-2 interior columns
    mov %rax, %rsi           # rsi = interior_width

    # If interior_width >= 4, do vector loop; else scalar
    cmp $4, %rsi
    jl .Lscalar_phase1

    # Vector loop for j=1..(j+3 <= n-2), processing 4 at a time
    # Initialize destination pointer B + 1*stride + 8 (starting at j=1)
    mov %r14, %rdi           # B base
    add %r12, %rdi           # B + stride (row 1)
    add $8, %rdi             # B + row1 + 1*8 (j=1)

    # Source pointers: 
    #   upper = r10, current = r15, lower = r11
    #   We need to offset by 8 for the first interior column

    # Vector loop counters
    mov $1, %r8              # j = 1

.Lvector_loop_phase1:
    # Load 4 elements from upper[j..j+3]
    vmovupd (%r10,%r8,8), %ymm0
    # Load 4 elements from current[j-1..j+2]
    vmovupd -8(%r15,%r8,8), %ymm1
    # Load 4 elements from current[j..j+3]
    vmovupd (%r15,%r8,8), %ymm2
    # Load 4 elements from current[j+1..j+4]
    vmovupd 8(%r15,%r8,8), %ymm3
    # Load 4 elements from lower[j..j+3]
    vmovupd (%r11,%r8,8), %ymm4

    # Sum: ymm0 = ymm0+ymm1+ymm2+ymm3+ymm4
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd %ymm6, %ymm0, %ymm0

    # Store to B[row][j..j+3]
    vmovupd %ymm0, (%rdi,%r8,8)

    # Increment j by 4
    add $4, %r8

    # Check if j+3 <= n-2  (i.e., j <= n-5)
    mov -8(%rsp), %rax       # n
    sub $5, %rax             # n-5
    cmp %rax, %r8
    jle .Lvector_loop_phase1

    # Remaining columns: j = r8 to n-2 (handle scalar)
    jmp .Lscalar_phase1_tail

.Lscalar_phase1:
    # Scalar loop from j=1
    mov $1, %r8

.Lscalar_phase1_tail:
    # Scalar loop: while j <= n-2
    mov -8(%rsp), %rax       # n
    sub $1, %rax             # n-1
    cmp %rax, %r8
    jge .Lrow_done_phase1

.Lscalar_loop_phase1:
    # Compute B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
    movsd (%r10,%r8,8), %xmm0   # upper[j]
    addsd (%r15,%r8,8), %xmm0   # + current[j]
    addsd -8(%r15,%r8,8), %xmm0 # + current[j-1]
    addsd 8(%r15,%r8,8), %xmm0  # + current[j+1]
    addsd (%r11,%r8,8), %xmm0   # + lower[j]
    mulsd %xmm7, %xmm0          # * 0.2
    movsd %xmm0, (%rdi,%r8,8)   # store to B

    inc %r8
    mov -8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %r8
    jl .Lscalar_loop_phase1

.Lrow_done_phase1:
    # Move to next row: advance all pointers by one row stride
    add %r12, %r10        # upper += stride
    add %r12, %r15        # current += stride
    add %r12, %r11        # lower += stride
    add %r12, %rdi        # B row pointer += stride

    inc %rcx              # i++
    mov -8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %rcx
    jl .Lrow_loop_phase1

.Lphase2_start:
    # Phase 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
    # Now read from B, write to A

    # Initialize row pointers for B and A
    mov $1, %rcx            # i = 1
    mov %r14, %r10          # upper = B base (row 0)
    lea (%r14,%r12), %r15   # current = B + stride (row 1)
    lea (%r14,%r12,2), %r11 # lower = B + 2*stride (row 2)

    # Destination: A + stride + 8 (row 1, j=1)
    mov %r13, %rdi          # A base
    add %r12, %rdi          # A + stride (row 1)
    add $8, %rdi            # + j=1 offset

    # Row loop for phase 2
    mov -8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %rcx
    jge .Louter_done

.Lrow_loop_phase2:
    # Column loop: j=1..n-2
    mov -8(%rsp), %rax
    sub $2, %rax            # interior_width = n-2
    mov %rax, %rsi

    cmp $4, %rsi
    jl .Lscalar_phase2

    # Vector loop
    mov $1, %r8

.Lvector_loop_phase2:
    vmovupd (%r10,%r8,8), %ymm0   # upper[j..j+3]
    vmovupd -8(%r15,%r8,8), %ymm1 # current[j-1..j+2]
    vmovupd (%r15,%r8,8), %ymm2   # current[j..j+3]
    vmovupd 8(%r15,%r8,8), %ymm3  # current[j+1..j+4]
    vmovupd (%r11,%r8,8), %ymm4   # lower[j..j+3]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm6, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi,%r8,8)

    add $4, %r8
    mov -8(%rsp), %rax
    sub $5, %rax
    cmp %rax, %r8
    jle .Lvector_loop_phase2

    jmp .Lscalar_phase2_tail

.Lscalar_phase2:
    mov $1, %r8

.Lscalar_phase2_tail:
    mov -8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %r8
    jge .Lrow_done_phase2

.Lscalar_loop_phase2:
    movsd (%r10,%r8,8), %xmm0   # upper[j]
    addsd (%r15,%r8,8), %xmm0   # current[j]
    addsd -8(%r15,%r8,8), %xmm0 # current[j-1]
    addsd 8(%r15,%r8,8), %xmm0  # current[j+1]
    addsd (%r11,%r8,8), %xmm0   # lower[j]
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rdi,%r8,8)

    inc %r8
    mov -8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %r8
    jl .Lscalar_loop_phase2

.Lrow_done_phase2:
    add %r12, %r10
    add %r12, %r15
    add %r12, %r11
    add %r12, %rdi

    inc %rcx
    mov -8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %rcx
    jl .Lrow_loop_phase2

.Louter_done:
    dec %rbx                # tsteps--
    test %rbx, %rbx
    jg .Louter_loop

.Ldone_outer:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
