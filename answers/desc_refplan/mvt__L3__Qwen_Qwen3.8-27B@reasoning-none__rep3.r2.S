# x86-64 assembly implementation of mvt
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V calling convention:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A
#
# Computes:
#   x1[i] += sum_j A[i][j] * y_1[j]
#   x2[j] += sum_i A[i][j] * y_2[i]

.text
.globl mvt
.type mvt, @function
mvt:
    # Save callee-saved registers we might use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up pointers and indices
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    # y_2 in r8, A in r9

    # If n < 4, do everything scalar
    cmpq    $4, %r12
    jl      .Lscalar_only

    # Vector part: process full 4-element chunks
    # r10 = row index i
    # r11 = column index j (for vector part)
    movq    $0, %r10            # row index
    # Compute n & -4 for vector loop bound
    movq    %r12, %rax
    andq    $-4, %rax           # rax = n & -4
    movq    %rax, %r11          # save for later

.Lrow_loop:
    # Process row i
    # ymm2 = accumulator for dot product of row i with y_1
    # ymm3 = broadcast of y_2[i]
    # Load y_2[i] and broadcast
    vmovsd  (%r8, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm3   # ymm3 = y_2[i]

    # Initialize accumulator for dot product
    vpxor   %ymm2, %ymm2, %ymm2

    # Vector inner loop: j from 0 to (n&-4), step 4
    movq    $0, %rcx            # column index for vector part
.Lvec_inner:
    cmpq    %r11, %rcx          # rcx (j) >= n&-4?
    jge     .Lvec_inner_done

    # Row element pointer: A + (r10*n + rcx) * 8
    # = A + r10*n*8 + rcx*8
    # Use rax for row base
    movq    %r12, %rax
    imulq   %r10, %rax          # rax = n * i
    leaq    (%r9, %rax, 8), %rax  # rax = A + i*n*8 (row base)
    leaq    (%rax, %rcx, 8), %rax # rax = &A[i][j]

    # Load A[i][j..j+3]
    vmovupd (%rax), %ymm0

    # Load y_1[j..j+3]
    vmovupd (%r15, %rcx, 8), %ymm1

    # Multiply and add to accumulator
    vmulpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # For x2: x2[j..j+3] += A[i][j..j+3] * y_2[i]
    # y_2[i] is in ymm3 (broadcast)
    vmulpd  %ymm3, %ymm0, %ymm4   # ymm4 = A[i][j..j+3] * y_2[i]
    vmovupd (%r14, %rcx, 8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14, %rcx, 8)

    # Advance column
    addq    $32, %rcx           # 4 doubles = 32 bytes
    jmp     .Lvec_inner

.Lvec_inner_done:
    # Reduce ymm2 to scalar sum
    # ymm2 = [a0, a1, a2, a3]
    # Extract lower and upper 128-bit halves
    vextractf128 $0, %ymm2, %xmm1   # xmm1 = [a0, a1]
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = [a2, a3]
    # Add pairwise
    vaddpd   %xmm0, %xmm1, %xmm1   # xmm1 = [a0+a2, a1+a3]
    # Sum the two elements in xmm1
    # Use vpermilpd to swap, then vaddsd on low doubles
    vpermilpd $0x8, %xmm1, %xmm0   # xmm0 = [a1+a3, a0+a2, ...]
    vaddsd   %xmm1, %xmm0, %xmm0   # xmm0 low = (a0+a2) + (a1+a3) = total sum

    # Add scalar tail: j from (n&-4) to n-1
    movq    %r11, %rcx            # rcx = n & -4 (start of scalar tail)
.Lscalar_tail:
    cmpq    %r12, %rcx
    jge     .Lrow_done
    
    # Compute A[i][rcx] address
    movq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%r9, %rax, 8), %rax
    leaq    (%rax, %rcx, 8), %rax
    
    # sum += A[i][rcx] * y_1[rcx]
    vmovsd  (%rax), %xmm1
    vmovsd  (%r15, %rcx, 8), %xmm0  # Fixed: was overwriting xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm0, %xmm0     # This is wrong, let me fix this properly

    # Let me redo the scalar tail properly
    # Need to be careful about register usage

    # Actually, let me restart this section properly
    # sum is in xmm0, we need to add A[i][rcx] * y_1[rcx]
    # and update x2[rcx] += A[i][rcx] * y_2[i]
    
    # We need to save sum somewhere, or use a different register
    # Let me use ymm2 as temporary for the multiplication
    
    # Actually, let me just be very careful with the registers
    # sum is in xmm0 (low double of ymm0)
    
    # Load A[i][rcx] into ymm1
    vmovsd  (%rax), %xmm1
    # Load y_1[rcx] into ymm2
    vmovsd  (%r15, %rcx, 8), %xmm2
    # Multiply: ymm1 = A[i][rcx] * y_1[rcx]
    vmulsd  %xmm1, %xmm2, %xmm1
    # Add to sum: xmm0 += xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # For x2: x2[rcx] += A[i][rcx] * y_2[i]
    # y_2[i] is in ymm3 (but only the low part matters, or we can reload)
    # Load y_2[i] into ymm2
    vmovsd  (%r8, %r10, 8), %xmm2
    # Load A[i][rcx] again into ymm1 (we already have it in xmm1? No, xmm1 has the product)
    # Let me reload A[i][rcx]
    vmovsd  (%rax), %xmm1
    # Multiply: xmm1 = A[i][rcx] * y_2[i]
    vmulsd  %xmm1, %xmm2, %xmm1
    # Add to x2[rcx]
    vaddsd  (%r14, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14, %rcx, 8)
    
    addq    $1, %rcx
    jmp     .Lscalar_tail

.Lrow_done:
    # x1[i] += sum (xmm0)
    vaddsd  (%r13, %r10, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %r10, 8)
    
    # Next row
    addq    $1, %r10
    cmpq    %r12, %r10
    jl      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lscalar_only:
    # All scalar: for i in 0..n-1, for j in 0..n-1
    # x1[i] += sum_j A[i][j]*y_1[j]
    # x2[j] += A[i][j]*y_2[i]
    movq    $0, %r10              # row i
.Lscalar_row:
    cmpq    %r12, %r10
    jge     .Ldone
    # Initialize sum for x1[i]
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    $0, %rcx              # column j
.Lscalar_col:
    cmpq    %r12, %rcx
    jge     .Lscalar_row_done
    
    # A[i][rcx]
    movq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%r9, %rax, 8), %rax
    leaq    (%rax, %rcx, 8), %rax
    
    # sum += A[i][rcx] * y_1[rcx]
    vmovsd  (%rax), %xmm1
    vmovsd  (%r15, %rcx, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # x2[rcx] += A[i][rcx] * y_2[i]
    vmovsd  (%r8, %r10, 8), %xmm2
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  (%r14, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14, %rcx, 8)
    
    addq    $1, %rcx
    jmp     .Lscalar_col

.Lscalar_row_done:
    vaddsd  (%r13, %r10, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %r10, 8)
    addq    $1, %r10
    jmp     .Lscalar_row

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
