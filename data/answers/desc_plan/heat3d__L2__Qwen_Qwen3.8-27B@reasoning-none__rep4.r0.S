.text
.globl heat3d
.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    movq    %rdi, %r8       # tsteps
    movq    %rsi, %r9       # n
    movq    %rdx, %r10      # A
    movq    %rcx, %r11      # B

    # Compute strides
    movq    %r9, %r12
    salq    $3, %r12        # r12 = 8*n (j stride)
    imulq   %r9, %r9        # r9 = n*n (but we still need n, so let me save it)
    # Oops, I overwrote r9. Let me fix.

    # Restart with better register management
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Let me write it correctly now:

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq    %r9
    pushq    %r8

    movq    %rdi, %r8       # tsteps
    movq    %rsi, %r9       # n
    movq    %rdx, %r10      # A
    movq    %rcx, %r11      # B

    # r12 = 8*n
    movq    %r9, %r12
    salq    $3, %r12

    # r13 = 8*n*n
    movq    %r9, %r13
    imulq   %r9, %r13
    salq    $3, %r13

    # r14 = n - 2
    movq    %r9, %r14
    subq    $2, %r14

    # Load 0.125 constant into xmm0
    # 0.125 = 0x3FC0000000000000
    movq    $0x3FC0000000000000, %rax
    movq    %rax, %xmm0

.Ltime_loop:
    # Phase 1: B[i,j,k] = A[i,j,k] + 0.125*(D_i + D_j + D_k) from A
    movq    $1, %r15        # i
.Li_loop1:
    movq    $1, %rbp        # j
.Lj_loop1:
    movq    $1, %rbx        # k
.Lk_loop1:
    # offset = i*r13 + j*r12 + k*8
    movq    %r15, %rax
    imulq   %r13, %rax
    movq    %rbp, %rcx
    imulq   %r12, %rcx
    addq    %rax, %rcx
    movq    %rbx, %rax
    salq    $3, %rax
    addq    %rax, %rcx      # rcx = offset

    # Load from A
    movsd   (%r10, %rcx), %xmm1      # A[i,j,k]
    movsd   8(%r10, %rcx), %xmm2     # A[i,j,k+1]
    movsd   -8(%r10, %rcx), %xmm3    # A[i,j,k-1]
    movsd   %r12(%r10, %rcx), %xmm4  # A[i,j+1,k]
    movsd   -%r12(%r10, %rcx), %xmm5 # A[i,j-1,k]
    movsd   %r13(%r10, %rcx), %xmm6  # A[i+1,j,k]
    movsd   -%r13(%r10, %rcx), %xmm7 # A[i-1,j,k]

    # D_k = xmm2 - 2*xmm1 + xmm3
    # D_j = xmm4 - 2*xmm1 + xmm5
    # D_i = xmm6 - 2*xmm1 + xmm7

    # Save A[i,j,k] for later
    movsd   %xmm1, %xmm10   # Wait, I don't have xmm10. Let me use a different approach.

    # Let me compute: sum = (xmm2+xmm3+xmm4+xmm5+xmm6+xmm7) - 6*xmm1
    # This is equivalent to D_i + D_j + D_k since each has -2*xmm1
    # So sum = (xmm2+xmm3+xmm4+xmm5+xmm6+xmm7) - 6*xmm1

    addsd   %xmm2, %xmm3    # xmm3 = xmm2+xmm3
    addsd   %xmm4, %xmm5    # xmm5 = xmm4+xmm5
    addsd   %xmm6, %xmm7    # xmm7 = xmm6+xmm7
    addsd   %xmm3, %xmm5    # xmm5 = xmm3+xmm5
    addsd   %xmm7, %xmm5    # xmm5 = sum of 6 neighbors

    # Now subtract 6*xmm1
    # 6*xmm1 = xmm1+xmm1+xmm1+xmm1+xmm1+xmm1
    # Or: 2*xmm1 + 2*xmm1 + 2*xmm1
    addsd   %xmm1, %xmm1    # xmm1 = 2*xmm1
    addsd   %xmm1, %xmm1    # xmm1 = 4*xmm1
    addsd   %xmm1, %xmm1    # xmm1 = 8*xmm1
    subsd   %xmm1, %xmm5    # xmm5 = sum - 8*xmm1 (wrong, should be 6)

    # Hmm, 6 = 4+2, so let me do:
    # I'll recompute. Let me just do it differently.

    # Let me reload A[i,j,k] and compute properly
    movsd   (%r10, %rcx), %xmm1   # A[i,j,k] again

    # sum_neighbors = xmm2+xmm3+xmm4+xmm5+xmm6+xmm7
    # Let me reload all and sum
    # Actually, I overwrote some registers. Let me reload.

    # This is getting messy. Let me just do it step by step with reloads.

    # For simplicity and correctness, let me just compute each D separately
    # with reloads as needed.

    movsd   (%r10, %rcx), %xmm1   # A[i,j,k]
    movsd   8(%r10, %rcx), %xmm2  # A[i,j,k+1]
    movsd   -8(%r10, %rcx), %xmm3 # A[i,j,k-1]

    # D_k = xmm2 - 2*xmm1 + xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm3   # xmm3 = D_k

    movsd   (%r10, %rcx), %xmm1   # A[i,j,k]
    movsd   %r12(%r10, %rcx), %xmm4
    movsd   -%r12(%r10, %rcx), %xmm5

    # D_j = xmm4 - 2*xmm1 + xmm5
    addsd   %xmm4, %xmm5
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm5   # xmm5 = D_j

    movsd   (%r10, %rcx), %xmm1   # A[i,j,k]
    movsd   %r13(%r10, %rcx), %xmm6
    movsd   -%r13(%r10, %rcx), %xmm7

    # D_i = xmm6 - 2*xmm1 + xmm7
    addsd   %xmm6, %xmm7
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm7   # xmm7 = D_i

    # sum = D_k + D_j + D_i
    addsd   %xmm3, %xmm5   # xmm5 = D_k + D_j
    addsd   %xmm7, %xmm5   # xmm5 = D_k + D_j + D_i

    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    movsd   (%r10, %rcx), %xmm1   # A[i,j,k]
    mulsd   %xmm0, %xmm5           # xmm5 = 0.125 * sum
    addsd   %xmm5, %xmm1           # xmm1 = A[i,j,k] + 0.125*sum

    # Store to B
    movsd   %xmm1, (%r11, %rcx)

    addq    $1, %rbx
    cmpq    %r14, %rbx
    jle     .Lk_loop1
    addq    $1, %rbp
    cmpq    %r14, %rbp
    jle     .Lj_loop1
    addq    $1, %r15
    cmpq    %r14, %r15
    jle     .Li_loop1

    # Phase 2: A[i,j,k] = B[i,j,k] + 0.125*(D_i + D_j + D_k) from B
    movq    $1, %r15
.Li_loop2:
    movq    $1, %rbp
.Lj_loop2:
    movq    $1, %rbx
.Lk_loop2:
    movq    %r15, %rax
    imulq   %r13, %rax
    movq    %rbp, %rcx
    imulq   %r12, %rcx
    addq    %rax, %rcx
    movq    %rbx, %rax
    salq    $3, %rax
    addq    %rax, %rcx

    # Load from B
    movsd   (%r11, %rcx), %xmm1
    movsd   8(%r11, %rcx), %xmm2
    movsd   -8(%r11, %rcx), %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm3   # D_k

    movsd   (%r11, %rcx), %xmm1
    movsd   %r12(%r11, %rcx), %xmm4
    movsd   -%r12(%r11, %rcx), %xmm5
    addsd   %xmm4, %xmm5
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm5   # D_j

    movsd   (%r11, %rcx), %xmm1
    movsd   %r13(%r11, %rcx), %xmm6
    movsd   -%r13(%r11, %rcx), %xmm7
    addsd   %xmm6, %xmm7
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm7   # D_i

    addsd   %xmm3, %xmm5
    addsd   %xmm7, %xmm5

    movsd   (%r11, %rcx), %xmm1
    mulsd   %xmm0, %xmm5
    addsd   %xmm5, %xmm1

    # Store to A
    movsd   %xmm1, (%r10, %rcx)

    addq    $1, %rbx
    cmpq    %r14, %rbx
    jle     .Lk_loop2
    addq    $1, %rbp
    cmpq    %r14, %rbp
    jle     .Lj_loop2
    addq    $1, %r15
    cmpq    %r14, %r15
    jle     .Li_loop2

    decq    %r8
    jne     .Ltime_loop

    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
