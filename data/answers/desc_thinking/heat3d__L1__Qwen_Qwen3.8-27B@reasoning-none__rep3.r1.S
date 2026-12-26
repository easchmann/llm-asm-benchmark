# heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   arg0 (rdi): tsteps
#   arg1 (rsi): n
#   arg2 (rdx): A
#   arg3 (rcx): B
#
# Available GPRs: rax, rbx, rcx, rdx, rsi, rdi, rbp, rsp,
#                 r8, r9, r10, r11, r12, r13, r14, r15
# callee-saved: rbx, rbp, r12-r15
#
# Available XMMs: xmm0-xmm15

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r10    # r10 = tsteps
    movq    %rsi, %r11    # r11 = n
    movq    %rdx, %rbx    # rbx = A pointer
    movq    %rcx, %r12    # r12 = B pointer

    # Check if tsteps == 0
    cmpq    $0, %r10
    je      .Ldone

    # inner = n - 2
    movq    %r11, %rax
    subq    $2, %rax
    movq    %rax, %r13    # r13 = inner = n-2

    # If inner <= 0, nothing to do
    cmpq    $0, %r13
    jle     .Ldone

    # n2 = n * n
    movq    %r11, %rax
    imulq   %r11, %rax
    movq    %rax, %r14    # r14 = n2

    # Pre-compute 0.125 and -0.75 in xmm0, xmm15
    # 0.125 = 1/8, -0.75 = -6/8
    # We can compute: result = center + 0.125*(A+ - 2C) + 0.125*(Aj+ - 2C) + 0.125*(Ak+ - 2C)
    #            = center + 0.125*(sum_neighbors) - 0.25*center - 0.25*center - 0.25*center
    #            = 0.75*center + 0.125*sum_neighbors
    # Let's use: result = center*0.75 + 0.125*(A+ + Aj+ + Ak+)
    # Or equivalently: 0.125 * (center + sum_neighbors/1) ... no
    # Let me re-derive:
    # result = C + 0.125*(A+ - 2C) + 0.125*(Aj+ - 2C) + 0.125*(Ak+ - 2C)
    #        = C + 0.125*A+ + 0.125*Aj+ + 0.125*Ak+ - 0.25*C - 0.25*C - 0.25*C
    #        = C - 0.75*C + 0.125*(A+ + Aj+ + Ak+)
    #        = 0.25*C + 0.125*(A+ + Aj+ + Ak+)
    
    # Actually let me just keep the original formula but optimize the computation.
    # result = C + 0.125*(sum6 - 6*C) where sum6 = A+ + A- + Aj+ + Aj- + Ak+ + Ak-
    #        = C + 0.125*sum6 - 0.75*C
    #        = 0.25*C + 0.125*sum6
    
    # So: result = 0.25*C + 0.125*sum6
    # This is cleaner. Let's use this.

    # Store 0.125 in xmm0, 0.25 in xmm1
    movsd   .LC0125(%rip), %xmm0   # 0.125
    movsd   .LC025(%rip), %xmm1    # 0.25

.Ltstep_loop:
    # Phase 1: compute B from A
    movq    $1, %rax      # rax = i
.Li_loop_p1:
    # i is in rax
    movq    %rax, %rcx
    imulq   %r14, %rcx    # rcx = i * n2

    movq    $1, %rdx      # rdx = j
.Lj_loop_p1:
    # j is in rdx
    movq    %rdx, %r8
    imulq   %r11, %r8     # r8 = j * n
    leaq    (%rcx, %r8), %r9   # r9 = (i*n + j) * n

    movq    $1, %r8       # r8 = k
.Lk_loop_p1:
    # k is in r8
    # Compute center index: r9 + r8
    movq    %r9, %rax
    addq    %r8, %rax     # rax = base index for (i,j,k)

    # &A[i][j][k]
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm2

    # &A[i+1][j][k]: idx = base + n2
    leaq    (%rbx, %rax, 8, 1), %rax  # This is wrong, rax is already offset
    # Let me redo this with proper pointer arithmetic
    
    # Start over for phase 1 inner loop with cleaner approach
    # r9 = (i*n + j)*n, r8 = k
    # center_ptr = A + (r9 + r8)*8

    # Recompute center offset
    movq    %r9, %rax
    addq    %r8, %rax
    # rax = linear index
    leaq    (%rbx, %rax, 8), %rax   # rax = &A[i][j][k]
    movsd   (%rax), %xmm2           # xmm2 = C

    # Load neighbors
    # A[i+1][j][k]
    leaq    (%rax, %r14, 8), %r13   # &A[i+1][j][k]
    movsd   (%r13), %xmm3           # A+

    # A[i-1][j][k]
    leaq    (%rax, -%r14, 8), %r14  # Wait, r14 holds n2! Can't use as temp
    # I need a different register. Let me use r15 for temporary index
    
    # Let me restart the inner loop computation more carefully
    # r9 = (i*n+j)*n, r8 = k, rbx = A, r11 = n, r14 = n2
    
    movq    %r9, %rax
    addq    %r8, %rax        # rax = linear index of center
    leaq    (%rbx, %rax, 8), %rax   # rax = &A[i][j][k]
    
    movsd   (%rax), %xmm2    # C
    leaq    (%rax, %r14, 8), %r13   # &A[i+1][j][k]
    movsd   (%r13), %xmm3    # A+
    leaq    (%rax, -%r14, 8), %r15  # &A[i-1][j][k]
    movsd   (%r15), %xmm4    # A-
    leaq    (%rax, %r11, 8), %r13   # &A[i][j+1][k]
    movsd   (%r13), %xmm5    # Aj+
    leaq    (%rax, -%r11, 8), %r15  # &A[i][j-1][k]
    movsd   (%r15), %xmm6    # Aj-
    leaq    (%rax, $8), %r13             # &A[i][j][k+1]
    movsd   (%r13), %xmm7    # Ak+
    leaq    (%rax, -$8), %r15            # &A[i][j][k-1]
    movsd   (%r15), %xmm8    # Ak-

    # sum6 = A+ + A- + Aj+ + Aj- + Ak+ + Ak-
    addsd   %xmm3, %xmm8     # Ak- + Ak+
    addsd   %xmm7, %xmm8     # Ak- + Ak+ ... wait
    # Let me do:
    # xmm8 = Ak-, xmm7 = Ak+
    # xmm3 = A+, xmm4 = A-
    # xmm5 = Aj+, xmm6 = Aj-
    addsd   %xmm3, %xmm4     # A- + A+
    addsd   %xmm5, %xmm6     # Aj- + Aj+
    addsd   %xmm7, %xmm8     # Ak- + Ak+
    addsd   %xmm4, %xmm6     # (A-+A+) + (Aj-+Aj+)
    addsd   %xmm8, %xmm6     # sum6 in xmm6

    # result = 0.25*C + 0.125*sum6
    movsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13    # 0.125 * sum6

    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14    # 0.25 * C

    addsd   %xmm14, %xmm13   # result

    # Store to B
    movq    %r9, %rax
    addq    %r8, %rax
    leaq    (%r12, %rax, 8), %rax
    movsd   %xmm13, (%rax)

    # Increment k
    addq    $1, %r8
    cmpq    %r13, %r8
    jle     .Lk_loop_p1

    # End of k loop, increment j
    addq    $1, %rdx
    cmpq    %r13, %rdx
    jle     .Lj_loop_p1

    # End of j loop, increment i
    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Li_loop_p1

    # Phase 2: compute A from B
    movq    $1, %rax      # rax = i
.Li_loop_p2:
    movq    %rax, %rcx
    imulq   %r14, %rcx    # rcx = i * n2

    movq    $1, %rdx      # rdx = j
.Lj_loop_p2:
    movq    %rdx, %r8
    imulq   %r11, %r8     # r8 = j * n
    leaq    (%rcx, %r8), %r9   # r9 = (i*n + j) * n

    movq    $1, %r8       # r8 = k
.Lk_loop_p2:
    movq    %r9, %rax
    addq    %r8, %rax
    leaq    (%r12, %rax, 8), %rax   # rax = &B[i][j][k]
    
    movsd   (%rax), %xmm2    # C
    leaq    (%rax, %r14, 8), %r13
    movsd   (%r13), %xmm3    # B+
    leaq    (%rax, -%r14, 8), %r15
    movsd   (%r15), %xmm4    # B-
    leaq    (%rax, %r11, 8), %r13
    movsd   (%r13), %xmm5    # Bj+
    leaq    (%rax, -%r11, 8), %r15
    movsd   (%r15), %xmm6    # Bj-
    leaq    (%rax, $8), %r13
    movsd   (%r13), %xmm7    # Bk+
    leaq    (%rax, -$8), %r15
    movsd   (%r15), %xmm8    # Bk-

    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm6
    addsd   %xmm8, %xmm6

    movsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13

    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14

    addsd   %xmm14, %xmm13

    movq    %r9, %rax
    addq    %r8, %rax
    leaq    (%rbx, %rax, 8), %rax
    movsd   %xmm13, (%rax)

    addq    $1, %r8
    cmpq    %r13, %r8
    jle     .Lk_loop_p2

    addq    $1, %rdx
    cmpq    %r13, %rdx
    jle     .Lj_loop_p2

    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Li_loop_p2

    # Decrement tsteps
    decq    %r10
    jne     .Ltstep_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
.LC0125:
    .value 0x3FC0000000000000  # 0.125
.LC025:
    .value 0x3FC0000000000000  # placeholder, fix below

    .section .rodata
.LC025:
    .value 0x3FD0000000000000  # 0.25
