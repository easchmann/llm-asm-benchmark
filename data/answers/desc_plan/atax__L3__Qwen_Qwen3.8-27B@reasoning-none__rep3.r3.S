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
    # We use 4 doubles per vector iteration (YMM width)
    # -------------------------------------------------------------------------
    testq %r12, %r12
    je .Lpass1_start     # If n==0, skip zeroing (though n>=1 per spec)

    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = 0

    # Calculate vector and scalar parts
    # q = n / 4 (number of 4-element chunks)
    movq %r12, %rax
    shrq $2, %rax          # rax = n / 4

    # Loop counter for vectors: count down
    movq %rax, %rcx        # rcx = number of chunks

.Lzero_vec:
    testq %rcx, %rcx
    je .Lzero_tail
    decq %rcx              # rcx is now index 0..q-1 for this iteration (we decrement first to use as index)
    # Actually, let's just use a forward loop with a counter.
    # Let's restart this logic cleanly to avoid confusion.

.Lzero_fixup:
    # Redo setup properly
    # q = n / 4
    movq %r12, %rax
    shrq $2, %rax          # rax = q

    # rcx = 0
    xorq %rcx, %rcx

.Lzero_vec_loop:
    cmpq %rax, %rcx
    jge .Lzero_tail

    # Store zero to y[rcx*4 .. rcx*4+3]
    # Address = r15 + rcx*4*8 = r15 + rcx*32
    # SIB scale is 8. So we need index = rcx*4.
    # Let's just use a separate register for the element offset.
    # Or simpler: loop rcx from 0 to n, step 4.
    # Address = r15 + rcx*8.
    vmovapd %ymm0, (%r15, %rcx, 8)
    addq $4, %rcx
    cmpq %rax, %rcx
    # Wait, rax is q (count). We want to stop when rcx >= q*4.
    # Let's store n/4*4 = n & ~3 in a register.
    # Let's use r10 for the limit.
    movq %r12, %r10
    andq $-4, %r10         # r10 = n & ~3

    cmpq %r10, %rcx
    jl .Lzero_vec_loop

.Lzero_tail:
    # Zero the remaining elements
    # rcx is currently at n & ~3
    # We need to zero from rcx to n-1
    cmpq %r12, %rcx
    jge .Lpass1_start

.Lzero_tail_loop:
    vmovsd %xmm0, (%r15, %rcx, 8)
    incq %rcx
    cmpq %r12, %rcx
    jl .Lzero_tail_loop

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

    # Limit for vector part: n & ~4 (since we process 4 doubles per YMM)
    # Let's pre-calculate the vector limit for this row (it's the same for all rows)
    # We can calculate it once outside the loop, but for simplicity inside is okay.
    # Let's use r11 for the vector limit (n & ~3)
    movq %r12, %r11
    andq $-4, %r11         # r11 = n & ~3

.Lpass1_vec:
    # Check if rcx + 4 <= n
    # Equivalent to rcx < r11
    cmpq %r11, %rcx
    jge .Lpass1_tail

    # Load 4 doubles from A_row + rcx*8
    vmovapd (%rdi, %rcx, 8), %ymm1

    # Load 4 doubles from x + rcx*8
    vmovapd (%r14, %rcx, 8), %ymm2

    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rcx
    jmp .Lpass1_vec

.Lpass1_tail:
    # rcx is the current index (n & ~3)
    # Initialize scalar accumulator xmm3 = 0
    vpxor %xmm3, %xmm3, %xmm3

    # Check if there are tail elements
    cmpq %r12, %rcx
    jge .Lpass1_reduce

.Lpass1_tail_loop:
    # Load A[i][rcx]
    vmovsd (%rdi, %rcx, 8), %xmm4
    # Load x[rcx]
    vmovsd (%r14, %rcx, 8), %xmm5
    # FMA scalar: xmm3 += xmm4 * xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm3
    
    incq %rcx
    cmpq %r12, %rcx
    jl .Lpass1_tail_loop

.Lpass1_reduce:
    # Reduce ymm0 to a scalar sum
    # ymm0 = [v0, v1, v2, v3]
    # Low 128 bits (xmm0 part of ymm0) = [v0, v1]
    # High 128 bits = [v2, v3]
    
    # Extract high 128 bits into xmm1
    # vextractf128 %xmm1, %ymm0, 1
    vextractf128 $1, %ymm0, %xmm1
    
    # Add high to low
    # xmm0 now contains [v0+v2, v1+v3]
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Now we have [s0, s1] in xmm0. We want s0+s1.
    # s0 is element 0, s1 is element 1.
    # Shuffle to swap: xmm1 = [s1, s0]
    vshufpd $1, %xmm0, %xmm1, %xmm1
    
    # Add: xmm1 = [s0+s1, s1+s0]
    vaddpd %xmm0, %xmm1, %xmm1
    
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
    
    # Vector limit: n & ~3
    movq %r12, %r11
    andq $-4, %r11

.Lpass2_vec:
    # Check if rcx + 4 <= n
    cmpq %r11, %rcx
    jge .Lpass2_tail

    # Load 4 doubles from A_row + rcx*8
    vmovapd (%rdi, %rcx, 8), %ymm2
    
    # Multiply by tmp[j]
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Load 4 doubles from y + rcx*8
    vmovapd (%r15, %rcx, 8), %ymm3
    
    # Add
    vaddpd %ymm2, %ymm3, %ymm3
    
    # Store back
    vmovapd %ymm3, (%r15, %rcx, 8)
    
    addq $4, %rcx
    jmp .Lpass2_vec

.Lpass2_tail:
    # rcx is the current index (n & ~3)
    # Check if there are tail elements
    cmpq %r12, %rcx
    jge .Lpass2_next_j

.Lpass2_tail_loop:
    vmovsd (%rdi, %rcx, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%r15, %rcx, 8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r15, %rcx, 8)
    
    incq %rcx
    cmpq %r12, %rcx
    jl .Lpass2_tail_loop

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
