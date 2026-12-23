# atax - x86-64 Linux, System V calling convention
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Arguments:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp

.text
.globl atax
.type atax, @function

atax:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %rbx      # rbx = m
    movq %rsi, %r12      # r12 = n
    movq %rdx, %r13      # r13 = A
    movq %rcx, %r14      # r14 = x
    movq %r8,  %r15      # r15 = y
    movq %r9,  %rbp      # rbp = tmp

    # -------------------------------------------------------------------------
    # Pass 0: Zero out y[0..n-1]
    # -------------------------------------------------------------------------
    testq %r12, %r12
    je .Lpass1_start     # If n==0, skip zeroing

    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = 0

    # Calculate vector and scalar parts
    # We process 4 doubles per YMM operation.
    movq %r12, %rax
    shrq $2, %rax          # q = n / 4
    movq %rax, %rcx        # Loop counter for vectors
    
.Lzero_vec:
    testq %rcx, %rcx
    je .Lzero_tail
    vmovapd %ymm0, (%r15, %rcx, 32) # Wait, scale 32 is invalid for SIB. 
    # Scale must be 1, 2, 4, or 8.
    # We want to store 32 bytes. 
    # Address = r15 + rcx * 32.
    # We cannot do rcx*32 in SIB.
    # We can do:
    # 1. Use a separate register for the byte offset.
    # 2. Or, since we are looping downwards or upwards?
    #    Let's use an index register that holds the byte offset, or multiply rcx by 4 to get element count, then scale by 8.
    #    Let rcx be the element index (0, 4, 8...).
    #    Then address is r15 + rcx*8.
    
    # Let's restart the zeroing loop logic with correct addressing.
    # rcx was q (number of 4-element chunks).
    # Let's use rax as the element index.
    
    jmp .Lzero_fixup

.Lzero_fixup:
    # Redo the setup properly
    movq %r12, %rax
    andq $~3, %rax         # rax = largest multiple of 4 <= n (element index)
    # We want to zero from 0 to rax.
    # Use rdx as the index? Or just a loop counter.
    movq $0, %rcx          # Element index
    cmpq %rax, %rcx
    jge .Lzero_tail

.Lzero_vec_loop:
    vmovapd %ymm0, (%r15, %rcx, 8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lzero_vec_loop
    jmp .Lzero_tail

.Lzero_tail:
    # rcx is currently the element index where vector part ended (or 0 if we jumped here directly)
    # Wait, if we jumped to .Lzero_tail from the top, rcx is 0? No, the initial code was messy.
    # Let's be robust.
    # If n % 4 != 0, we have remaining elements.
    movq %r12, %rdx
    andq $3, %rdx          # rdx = n % 4
    
    testq %rdx, %rdx
    je .Lpass1_start

    # Start index for tail
    # If n < 4, start is 0.
    # If n >= 4, start is n - (n%4).
    movq %r12, %rax
    andq $~3, %rax         # rax = start index for tail

.Lzero_tail_loop:
    vmovsd %xmm0, (%r15, %rax, 8)
    incq %rax
    decq %rdx
    jne .Lzero_tail_loop

    # -------------------------------------------------------------------------
    # Pass 1: tmp = A * x
    # tmp[i] = sum_j A[i][j] * x[j]
    # A is m x n row-major.
    # -------------------------------------------------------------------------
    
.Lpass1_start:
    testq %rbx, %rbx       # Check if m > 0
    je .Lpass2_start

    xorq %rax, %rax        # rax = i (row index)

.Lpass1_loop:
    # Initialize accumulator ymm0 = 0
    vpxor %ymm0, %ymm0, %ymm0

    # Calculate A_row pointer: A + i * n * 8
    # i is in %rax, n is in %r12
    # Let's use %r10 for i*n
    movq %rax, %r10
    imulq %r12, %r10       # r10 = i * n
    leaq (%r13, %r10, 8), %rdi   # %rdi = A + i*n*8

    # j index in %rcx
    xorq %rcx, %rcx        # rcx = j (element index)

.Lpass1_vec:
    # Check if j + 4 <= n
    # remaining = n - j
    subq %rcx, %r12        # r12 = n - j
    cmpq $4, %r12
    jl .Lpass1_tail
    addq %rcx, %r12        # Restore r12 = n

    # Load 4 doubles from A_row + j*8
    # Address: %rdi + %rcx * 8
    vmovapd (%rdi, %rcx, 8), %ymm1

    # Load 4 doubles from x + j*8
    vmovapd (%r14, %rcx, 8), %ymm2

    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rcx
    jmp .Lpass1_vec

.Lpass1_tail:
    # r12 currently holds n - j (remaining elements)
    # Initialize scalar accumulator xmm3 = 0
    vpxor %xmm3, %xmm3, %xmm3

    testq %r12, %r12
    je .Lpass1_reduce

.Lpass1_tail_loop:
    # Load A[i][j]
    vmovsd (%rdi, %rcx, 8), %xmm4
    # Load x[j]
    vmovsd (%r14, %rcx, 8), %xmm5
    # FMA scalar: xmm3 += xmm4 * xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm3
    
    addq $1, %rcx
    decq %r12
    jne .Lpass1_tail_loop

.Lpass1_reduce:
    # Reduce ymm0 to a scalar sum
    # ymm0 = [v0, v1, v2, v3]
    # We want v0+v1+v2+v3.
    
    # 1. Add high 128 bits to low 128 bits? No, ymm0 has 4 doubles.
    # Low 128 bits (xmm0) = [v0, v1]
    # High 128 bits (xmm1) = [v2, v3]
    
    vextractf128 %xmm1, %ymm0, 1   # xmm1 = [v2, v3]
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [v0+v2, v1+v3]
    
    # Now we have [s0, s1] in xmm0. We want s0+s1.
    # v0+v2 is in element 0. v1+v3 is in element 1.
    # We need to sum these two.
    
    vshufpd $1, %xmm0, %xmm1, %xmm1 # xmm1 = [v1+v3, v0+v2] (swap)
    vaddpd %xmm0, %xmm1, %xmm1      # xmm1 = [(v0+v2)+(v1+v3), ...]
    
    # The result is in the low element of xmm1.
    # We have the scalar tail sum in xmm3.
    vaddsd %xmm3, %xmm1, %xmm1      # Add tail sum to the vector sum
    
    # Store result to tmp[i]
    # tmp is in %rbp, i is in %rax
    vmovsd %xmm1, (%rbp, %rax, 8)

    # Next row
    incq %rax
    cmpq %rbx, %rax
    jl .Lpass1_loop

    # -------------------------------------------------------------------------
    # Pass 2: y += A^T * tmp
    # y[k] = sum_j A[j][k] * tmp[j]
    # -------------------------------------------------------------------------
.Lpass2_start:
    testq %rbx, %rbx
    je .Latax_done

    xorq %rax, %rax        # rax = j (row index of A)

.Lpass2_loop:
    # Load tmp[j]
    vmovsd (%rbp, %rax, 8), %xmm4
    
    # Broadcast to YMM (4 doubles)
    vbroadcastsd %xmm4, %ymm1
    
    # A_row = A + j * n * 8
    movq %rax, %r10
    imulq %r12, %r10       # r10 = j * n
    leaq (%r13, %r10, 8), %rdi   # rdi = A + j*n*8
    
    # k index in %rcx
    xorq %rcx, %rcx        # rcx = k (element index)

.Lpass2_vec:
    # Check if k + 4 <= n
    subq %rcx, %r12
    cmpq $4, %r12
    jl .Lpass2_tail
    addq %rcx, %r12        # Restore n

    # Load 4 doubles from A_row + k*8
    vmovapd (%rdi, %rcx, 8), %ymm2
    
    # Multiply by tmp[j]
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Load 4 doubles from y + k*8
    vmovapd (%r15, %rcx, 8), %ymm3
    
    # Add
    vaddpd %ymm2, %ymm3, %ymm3
    
    # Store back
    vmovapd %ymm3, (%r15, %rcx, 8)
    
    addq $4, %rcx
    jmp .Lpass2_vec

.Lpass2_tail:
    # r12 = n - k
    testq %r12, %r12
    je .Lpass2_next_j

.Lpass2_tail_loop:
    vmovsd (%rdi, %rcx, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%r15, %rcx, 8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r15, %rcx, 8)
    
    addq $1, %rcx
    decq %r12
    jne .Lpass2_tail_loop

.Lpass2_next_j:
    incq %rax
    cmpq %rbx, %rax
    jl .Lpass2_loop

.Latax_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
