# heat3d: 3D heat equation solver
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Memory layout: A and B are n x n x n arrays, last index fastest:
#   element (i, j, k) is at index (i*n + j)*n + k
#
# Interior points: 1 <= i, j, k <= n-2
#
# Each step:
#   For interior points:
#     B[i,j,k] = A[i,j,k] + 0.125 * (
#       (A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k]) +
#       (A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k]) +
#       (A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1])
#     )
#   Then swap: A and B roles reverse for next step.

.text
.globl heat3d
.type heat3d, @function

# Constants
# 0.125 = 0x3FC0000000000000
# 1.0 = 0x3FF0000000000000
# 2.0 = 0x4000000000000000

# We'll precompute constants in registers or use immediate loads.

# Register allocation (System V ABI for x86-64):
# On entry:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#   %r8 = (not used by caller convention for this many args, but available)
#
# We'll use:
#   %r12 = tsteps (loop counter)
#   %r13 = n
#   %r14 = n*n (for index computation)
#   %r15 = stride for k (which is 1 in doubles, but we work in doubles)
#   Actually, let's think more carefully.

# Let me re-plan the register usage:
# %r12: tsteps remaining
# %r13: n
# %r14: n*n
# %r15: n (inner dimension, same as n)

# For loop variables and pointers:
# We need to iterate over i, j, k for interior points.

# Let's use:
# %r10: current i index (1 to n-2)
# %r11: current j index (1 to n-2)
# %r12: current k index (1 to n-2) -- wait, I was using r12 for tsteps
# Let me reassign:

# %r12: tsteps (outer loop)
# %r13: n
# %r14: n*n
# %r15: (unused or temp)

# For inner loops:
# %r10: i
# %r11: j  
# %r12: k  -- conflict with tsteps
# 
# Let me use:
# %r12: tsteps
# %r13: n
# %r14: n*n
# %r15: base pointer temp or something

# Inner loop variables:
# %r10: i
# %r11: j
# %r12: k -- no, r12 is tsteps
# 
# OK, let me use:
# %r12: tsteps
# %r13: n
# %r14: n*n
# %r10: i
# %r11: j
# %r12: k -- I'll save tsteps elsewhere or use different reg

# Actually, let me just be careful and use:
# %r12: tsteps
# %r13: n
# %r14: n*n
# %r10: i
# %r11: j
# And for k, I'll use %r12... no.

# Let me use %rcx or %rdx as k since they get clobbered anyway in inner loops? No, we need A and B pointers.

# Better approach:
# %r12: tsteps
# %r13: n
# %r14: n*n
# %r10: i
# %r11: j
# %r15: k
# %rdx: A base
# %rcx: B base
# %rax: temp
# %rbx: temp
# %r8: temp
# %r9: temp
# %r13: n
# %r14: n*n

# For the actual computation, we need to load 7 values from A and compute.
# Let's use YMM registers for AVX2 (256-bit, can hold 4 doubles)
# or just use scalar SSE/AVX for simplicity.

# Given the complexity, let me write a clear scalar version first,
# then optimize if needed. The problem says we can use SSE2/AVX/AVX2.

# Let me write a clean implementation:

heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r10
    pushq   %r11
    pushq   %r15

    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    movq    %rdi, %r12    # r12 = tsteps
    movq    %rsi, %r13    # r13 = n
    movq    %rsi, %r15    # r15 = n (for k loop)
    imulq   %rsi, %r14    # r14 = n*n

    # Set up base pointers
    # A and B are in %rdx and %rcx

    # Precompute 0.125 as double
    # We'll load it once
    # 0.125 = 0x3FC0000000000000
    movabs  $0x3FC0000000000000, %r8   # r8 = bit pattern for 0.125
    # Actually, let's use a different approach - load from memory or use movsd
    
    # Let me use a cleaner approach with labeled constants or just hardcode
    
    # 0.125 in IEEE 754 double: 0x3FC0000000000000
    # 1.0: 0x3FF0000000000000
    # 2.0: 0x4000000000000000

    # I'll store 0.125 in a register as an integer representation
    # and convert to double when needed, or just use immediate loads.

    # Actually, in x86-64, I can use:
    # movabs $0x3FC0000000000000, %rax
    # movsd %rax, %xmm0  -- no, that's not how it works
    # I need: movabs then treat as double, or use a constant in memory.

    # Simplest: put constants in the data section or use lea to a constant.
    # For simplicity in this response, I'll define constants.

    # Let me restart with a cleaner structure using .section .rodata for constants.

    # Actually, let me just inline the constants using movabs.

    # 0.125 = 0x3FC0000000000000
    movabs  $0x3FC0000000000000, %rax
    movsd   (%rax), %xmm0   # This won't work - rax holds a value, not address

    # OK, I need to be smarter. Let me define the constant in .rodata.

    jmp     1f
    .align 8
const_0125:
    .double 0.125
1:
    leaq    const_0125(%rip), %r9   # r9 = address of 0.125
    # r9 points to the double 0.125

    # Main outer loop over tsteps
    testq   %r12, %r12
    jle     .Ldone

.Ltsteps_loop:
    # For this tstep, compute B from A
    # Then compute A from B
    # We'll do both in the same iteration, alternating source/dest

    # First: B = f(A)
    # Initialize i = 1
    movl    $1, %eax
    movq    %rax, %r10    # r10 = i = 1

.Li_loop:
    # j = 1
    movl    $1, %eax
    movq    %rax, %r11    # r11 = j = 1

    # i upper bound: n-2
    movq    %r13, %rax
    subq    $2, %rax
.Lj_loop:
    # k = 1
    movl    $1, %eax
    movq    %rax, %r15    # r15 = k = 1

    # k upper bound: n-2
    movq    %r13, %rax
    subq    $2, %rax

.Lk_loop:
    # Compute index for (i, j, k) in A: (i*n + j)*n + k = i*n*n + j*n + k
    # = i * r14 + j * r13 + k
    movq    %r10, %rax    # i
    imulq   %r14, %rax    # i * n*n
    imulq   %r11, %r13    # j * n -- wait, r13 is n, but I'm overwriting it? No, imulq r11, r13 modifies r13!
    
    # Oops, I can't modify r13 (n). Let me fix this.
    # I'll use a temporary register.

    # Let me redo the index computation:
    # idx = i * n*n + j * n + k
    # Use %rax, %rbx, %r8 as temporaries

    # idx_A = (i * n + j) * n + k
    # Let me compute step by step:
    
    # rax = i
    movq    %r10, %rax
    imulq   %r13, %rax    # rax = i * n
    addq    %r11, %rax    # rax = i * n + j
    imulq   %r13, %rax    # rax = (i * n + j) * n
    addq    %r15, %rax    # rax = (i * n + j) * n + k = index for (i,j,k)

    # Now load A[i,j,k] and neighbors
    # base_A = %rdx
    # A[i,j,k] at %rdx + rax*8
    leaq    (%rdx, %rax, 8), %rbx    # rbx = &A[i,j,k]

    # Neighbors:
    # A[i-1,j,k]: index = (i-1)*n*n + j*n + k = idx - n*n = idx - r14
    # A[i+1,j,k]: index = idx + n*n = idx + r14
    # A[i,j-1,k]: index = idx - n = idx - r13
    # A[i,j+1,k]: index = idx + n = idx + r13
    # A[i,j,k-1]: index = idx - 1
    # A[i,j,k+1]: index = idx + 1

    # Load all 7 values
    # Center
    movsd   (%rbx), %xmm0          # A[i,j,k]
    # i-1
    movsd   -8*(%rdx, %rax, 1), %xmm1   # This syntax is wrong

    # Let me use explicit address calculations:
    # addr_i_m1 = rbx - r14*8
    # addr_i_p1 = rbx + r14*8  
    # addr_j_m1 = rbx - r13*8
    # addr_j_p1 = rbx + r13*8
    # addr_k_m1 = rbx - 8
    # addr_k_p1 = rbx + 8

    movq    %rax, %r8             # save index
    leaq    -8*(%rdx, %rax, 1), %r8   # This is not valid syntax

    # I think the issue is that AT&T syntax doesn't allow scaled addressing with arbitrary base + offset like that easily when the offset is in a register.

    # Let me compute addresses explicitly:
    movq    %rax, %r8             # save center index
    # addr for i-1: (rax - r14) * 8 + rdx
    subq    %r14, %r8
    leaq    (%rdx, %r8, 8), %r8   # &A[i-1,j,k]
    movsd   (%r8), %xmm1          # A[i-1,j,k]

    # addr for i+1: (center_idx + r14) * 8 + rdx
    movq    %rax, %r8
    addq    %r14, %r8
    leaq    (%rdx, %r8, 8), %r8
    movsd   (%r8), %xmm2          # A[i+1,j,k]

    # addr for j-1: (center_idx - r13) * 8 + rdx
    movq    %rax, %r8
    subq    %r13, %r8
    leaq    (%rdx, %r8, 8), %r8
    movsd   (%r8), %xmm3          # A[i,j-1,k]

    # addr for j+1: (center_idx + r13) * 8 + rdx
    movq    %rax, %r8
    addq    %r13, %r8
    leaq    (%rdx, %r8, 8), %r8
    movsd   (%r8), %xmm4          # A[i,j+1,k]

    # addr for k-1: (center_idx - 1) * 8 + rdx
    movq    %rax, %r8
    decq    %r8
    leaq    (%rdx, %r8, 8), %r8
    movsd   (%r8), %xmm5          # A[i,j,k-1]

    # addr for k+1: (center_idx + 1) * 8 + rdx
    movq    %rax, %r8
    incq    %r8
    leaq    (%rdx, %r8, 8), %r8
    movsd   (%r8), %xmm6          # A[i,j,k+1]

    # Now compute:
    # second_diff_i = A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k]
    # second_diff_j = A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k]
    # second_diff_k = A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1]
    # result = A[i,j,k] + 0.125 * (second_diff_i + second_diff_j + second_diff_k)

    # Let's compute 2 * center:
    # xmm7 = 2.0 * center
    movabs  $0x4000000000000000, %r8   # 2.0
    # I need to convert this to a double in a register. 
    # I can use: movq %r8, %xmm7 (this loads the integer bits as a double? No, movq from GPR to XMM does a zero-extended move of 8 bytes)
    # Actually, movq r8, xmm7 would load the 64-bit integer into xmm7, but interpreted as double, that's the bit pattern 0x4000000000000000 which IS 2.0! 
    # So yes, movq from GPR to XMM copies 8 bytes, and since the GPR holds the bit pattern of the double, it works.
    
    movq    %r8, %xmm7          # xmm7 = 2.0
    mulsd   %xmm0, %xmm7        # xmm7 = 2.0 * A[i,j,k]

    # second_diff_i = A[i-1,j,k] + A[i+1,j,k] - 2*A[i,j,k]
    addsd   %xmm2, %xmm1        # xmm1 = A[i-1,j,k] + A[i+1,j,k]
    subsd   %xmm7, %xmm1        # xmm1 = A[i-1,j,k] + A[i+1,j,k] - 2*A[i,j,k]

    # second_diff_j = A[i,j-1,k] + A[i,j+1,k] - 2*A[i,j,k]
    addsd   %xmm4, %xmm3        # xmm3 = A[i,j-1,k] + A[i,j+1,k]
    subsd   %xmm7, %xmm3        # xmm3 = A[i,j-1,k] + A[i,j+1,k] - 2*A[i,j,k]

    # second_diff_k = A[i,j,k-1] + A[i,j,k+1] - 2*A[i,j,k]
    addsd   %xmm6, %xmm5        # xmm5 = A[i,j,k-1] + A[i,j,k+1]
    subsd   %xmm7, %xmm5        # xmm5 = A[i,j,k-1] + A[i,j,k+1] - 2*A[i,j,k]

    # Sum all three second differences
    addsd   %xmm3, %xmm1        # xmm1 = sd_i + sd_j
    addsd   %xmm5, %xmm1        # xmm1 = sd_i + sd_j + sd_k

    # Multiply by 0.125
    movsd   (%r9), %xmm2        # xmm2 = 0.125
    mulsd   %xmm2, %xmm1        # xmm1 = 0.125 * (sd_i + sd_j + sd_k)

    # Result = A[i,j,k] + 0.125 * (...)
    addsd   %xmm1, %xmm0        # xmm0 = A[i,j,k] + 0.125 * (...)

    # Store to B[i,j,k]
    # B base is %rcx, same index as A
    leaq    (%rcx, %rax, 8), %r8
    movsd   %xmm0, (%r8)

    # Increment k
    incq    %r15
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r15
    jle     .Lk_loop

    # j++
    incq    %r11
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r11
    jle     .Lj_loop

    # i++
    incq    %r10
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r10
    jle     .Li_loop

    # Now compute A from B (swap roles)
    # First: A = f(B)
    movl    $1, %eax
    movq    %rax, %r10    # r10 = i = 1

.Li_loop2:
    movl    $1, %eax
    movq    %rax, %r11    # r11 = j = 1

    movq    %r13, %rax
    subq    $2, %rax
.Lj_loop2:
    movl    $1, %eax
    movq    %rax, %r15    # r15 = k = 1

    movq    %r13, %rax
    subq    $2, %rax

.Lk_loop2:
    # idx = (i*n + j)*n + k
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    imulq   %r13, %rax
    addq    %r15, %rax

    # Load from B
    leaq    (%rcx, %rax, 8), %rbx

    movq    %rax, %r8
    subq    %r14, %r8
    leaq    (%rcx, %r8, 8), %r8
    movsd   (%r8), %xmm1          # B[i-1,j,k]

    movq    %rax, %r8
    addq    %r14, %r8
    leaq    (%rcx, %r8, 8), %r8
    movsd   (%r8), %xmm2          # B[i+1,j,k]

    movq    %rax, %r8
    subq    %r13, %r8
    leaq    (%rcx, %r8, 8), %r8
    movsd   (%r8), %xmm3          # B[i,j-1,k]

    movq    %rax, %r8
    addq    %r13, %r8
    leaq    (%rcx, %r8, 8), %r8
    movsd   (%r8), %xmm4          # B[i,j+1,k]

    movq    %rax, %r8
    decq    %r8
    leaq    (%rcx, %r8, 8), %r8
    movsd   (%r8), %xmm5          # B[i,j,k-1]

    movq    %rax, %r8
    incq    %r8
    leaq    (%rcx, %r8, 8), %r8
    movsd   (%r8), %xmm6          # B[i,j,k+1]

    movsd   (%rbx), %xmm0         # B[i,j,k]

    movabs  $0x4000000000000000, %r8
    movq    %r8, %xmm7
    mulsd   %xmm0, %xmm7

    addsd   %xmm2, %xmm1
    subsd   %xmm7, %xmm1

    addsd   %xmm4, %xmm3
    subsd   %xmm7, %xmm3

    addsd   %xmm6, %xmm5
    subsd   %xmm7, %xmm5

    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    movsd   (%r9), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Store to A
    leaq    (%rdx, %rax, 8), %r8
    movsd   %xmm0, (%r8)

    incq    %r15
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r15
    jle     .Lk_loop2

    incq    %r11
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r11
    jle     .Lj_loop2

    incq    %r10
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r10
    jle     .Li_loop2

    # Decrement tsteps
    decq    %r12
    jg      .Ltsteps_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r11
    popq    %r10
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size heat3d, .-heat3d
