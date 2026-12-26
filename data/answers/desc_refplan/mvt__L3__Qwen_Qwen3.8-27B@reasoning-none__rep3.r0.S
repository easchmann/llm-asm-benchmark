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
    movsd   (%r8, %r10, 8), %xmm0
    vextractf128 $0, %ymm0, %xmm1
    # Actually, let's just use vmovsd and vbroadcastsd
    vmovsd  (%r8, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm3   # ymm3 = y_2[i]

    # Initialize accumulator for dot product
    vpxor   %ymm2, %ymm2, %ymm2

    # Vector inner loop: j from 0 to (n&-4), step 4
    movq    $0, %rcx            # column index for vector part
    # A row pointer: A + i*n*8
    # We need to compute base of row i: A + (r10 * n) * 8
    # Let's use r11 as temporary for row base offset... but r11 holds n&-4
    # Use rax for row base? No, rax holds n&-4 too.
    # Let me restructure: compute row base in a register

    # Row base = A + r10 * n * 8
    # We'll compute this each iteration
.Lvec_inner:
    cmpq    %r11, %rcx          # rcx (j) >= n&-4?
    jge     .Lvec_inner_done

    # Row element pointer: A + (r10*n + rcx) * 8
    # = A + r10*n*8 + rcx*8
    # Let me compute: r9 + r10*n*8 + rcx*8
    # Use lea or compute with imul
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
    addq    $4, %rcx
    jmp     .Lvec_inner

.Lvec_inner_done:
    # Reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm0
    vextractf128 $0, %ymm2, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    # xmm1 now has lower 2 elements summed... wait, vaddsd adds low doubles
    # Let me do this properly:
    # ymm2 has 4 doubles. We need sum of all 4.
    # Use vpermilpd or just extract and add all four.
    
    # Actually, let me redo the reduction:
    # ymm2 = [a0, a1, a2, a3]
    # We want a0 + a1 + a2 + a3
    # vextractf128 $0, %ymm2, %xmm1  -> xmm1 = [a0, a1]
    # vextractf128 $1, %ymm2, %xmm0  -> xmm0 = [a2, a3]
    # vaddpd  %xmm0, %xmm1, %xmm1   -> xmm1 = [a0+a2, a1+a3]
    # Then vaddsd  low:  vextractf128... hmm
    # Let me just:
    # vpermilpd $0x5, %ymm2, %ymm4  -> [a2, a3, a0, a1]... no that's not right
    
    # Simpler approach for 4-element sum:
    # Already have ymm2 with 4 values. Let me extract all 4 and add.
    
    # Let me use a cleaner reduction:
    # vextractf128 $0, %ymm2, %xmm1  # [a0, a1]
    # vextractf128 $1, %ymm2, %xmm0  # [a2, a3]
    # vaddpd   %xmm0, %xmm1, %xmm1  # [a0+a2, a1+a3]
    # # Now add the two doubles in xmm1
    # vextractf128 $0, %xmm1, %xmm0  # a0+a2
    # vextractf128 $1, %xmm1, %xmm1  # a1+a3  -- wait vextractf128 from xmm doesn't work like that
    
    # Actually in x86, to add the two doubles in an XMM register:
    # vaddsd %xmm1, %xmm1, %xmm1 would add low+low which is wrong.
    # Use: vpermilpd to swap, then vaddpd
    # Or: haddpd
    vextractf128 $0, %ymm2, %xmm1   # xmm1 = [a0, a1]
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = [a2, a3]
    vaddpd   %xmm0, %xmm1, %xmm1   # xmm1 = [a0+a2, a1+a3]
    # Now sum the two elements in xmm1
    vshufpd  $0x1, %xmm1, %xmm1, %xmm0  # xmm0 = [a1+a3, a0+a2, a1+a3, a0+a2]... 
    # Actually vshufpd with $0x1 takes high element from each half:
    # xmm0[0] = xmm1[1], xmm0[1] = xmm1[1], xmm0[2] = xmm1[1], xmm0[3] = xmm1[1]
    # That's not what I want. Let me just use:
    # The low double of xmm1 is a0+a2, high is a1+a3
    # Add them:
    # vaddsd xmm1 (low) + ... I need to add low and high of same register.
    # Use: vpermilpd $0x8, %xmm1, %xmm0  # swap: xmm0 = [a1+a3, a0+a2]
    # Then vaddsd %xmm1, %xmm0, %xmm0   # low: (a1+a3) + (a0+a2)
    
    # Let me just do it the straightforward way:
    # I already computed xmm1 = [a0+a2, a1+a3] above.
    # Now:
    vpermilpd $0x8, %xmm1, %xmm0   # xmm0 = [a1+a3, a0+a2, ...]
    vaddsd   %xmm1, %xmm0, %xmm0   # xmm0 = [a1+a3 + a0+a2, ...]
    # Wait, vaddsd adds the low doubles. xmm1 low = a0+a2, xmm0 low = a1+a3.
    # So xmm0 low = (a0+a2) + (a1+a3) = total sum. Good.
    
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
    vmulsd  (%r15, %rcx, 8), (%rax), %xmm0  # This won't work as expected
    # Let me load separately
    vmovsd  (%r15, %rcx, 8), %xmm1
    vmulsd  (%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # x2[rcx] += A[i][rcx] * y_2[i]
    # y_2[i] is still in ymm3 (we need the scalar value)
    vextractf128 $0, %ymm3, %xmm1
    # Use low double of ymm3 which is y_2[i]
    # Actually, let me reload y_2[i] scalar
    vmovsd  (%r8, %r10, 8), %xmm1
    vmulsd  (%rax), %xmm1, %xmm1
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
    vmovsd  (%r15, %rcx, 8), %xmm1
    vmulsd  (%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # x2[rcx] += A[i][rcx] * y_2[i]
    vmovsd  (%r8, %r10, 8), %xmm1
    vmulsd  (%rax), %xmm1, %xmm1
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
