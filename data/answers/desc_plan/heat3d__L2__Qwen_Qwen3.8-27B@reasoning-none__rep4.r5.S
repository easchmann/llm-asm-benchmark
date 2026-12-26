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

    # Save arguments
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Compute strides in bytes
    movq    %r13, %rax
    salq    $3, %rax        # rax = 8*n (j-stride in bytes)
    movq    %r13, %rcx
    imulq   %rax, %rcx      # rcx = 8*n*n (i-stride in bytes)
    movq    %rcx, %r11      # r11 = 8*n*n  (i-stride)
    movq    %rax, %r10      # r10 = 8*n    (j-stride)
    movq    %r13, %r9       # r9 = n-2 (max index for interior)
    subq    $2, %r9

    # Load 0.125 into xmm0
    movq    $0x3FC0000000000000, %rax
    movq    %rax, %xmm0

.Ltime_loop:
    # Phase 1: B[i,j,k] = A[i,j,k] + 0.125*(D_i + D_j + D_k)
    movq    $1, %rbp        # i = 1
.Li_loop1:
    movq    $1, %rbx        # j = 1
.Lj_loop1:
    movq    $1, %rax        # k = 1
.Lk_loop1:
    # Compute byte offset: i*8nn + j*8n + k*8
    movq    %rbp, %r8
    imulq   %r11, %r8       # r8 = i * 8nn
    movq    %rbx, %rcx
    imulq   %r10, %rcx      # rcx = j * 8n
    addq    %rcx, %r8       # r8 = i*8nn + j*8n
    movq    %rax, %rcx
    salq    $3, %rcx        # rcx = k * 8
    addq    %rcx, %r8       # r8 = total offset in bytes

    # D_k: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movsd   8(%r14,%r8), %xmm1      # A[i,j,k+1]
    subq    $8, %r8
    movsd   (%r14,%r8), %xmm2       # A[i,j,k-1]
    addq    $8, %r8
    addsd   %xmm2, %xmm1            # xmm1 = A[i,j,k+1] + A[i,j,k-1]
    movsd   (%r14,%r8), %xmm3       # A[i,j,k]
    addsd   %xmm3, %xmm3            # xmm3 = 2*A[i,j,k]
    subsd   %xmm3, %xmm1            # xmm1 = D_k

    # D_j: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    leaq    (%r8,%r10), %r9         # r9 = offset + 8n
    movsd   (%r14,%r9), %xmm4       # A[i,j+1,k]
    leaq    (%r8,%r10), %r9
    subq    %r10, %r9               # r9 = offset - 8n
    movsd   (%r14,%r9), %xmm5       # A[i,j-1,k]
    addsd   %xmm5, %xmm4            # xmm4 = A[i,j+1,k] + A[i,j-1,k]
    movsd   (%r14,%r8), %xmm3       # A[i,j,k]
    addsd   %xmm3, %xmm3            # xmm3 = 2*A[i,j,k]
    subsd   %xmm3, %xmm4            # xmm4 = D_j

    # D_i: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    leaq    (%r8,%r11), %r9         # r9 = offset + 8nn
    movsd   (%r14,%r9), %xmm6       # A[i+1,j,k]
    leaq    (%r8,%r11), %r9
    subq    %r11, %r9               # r9 = offset - 8nn
    movsd   (%r14,%r9), %xmm7       # A[i-1,j,k]
    addsd   %xmm7, %xmm6            # xmm6 = A[i+1,j,k] + A[i-1,j,k]
    movsd   (%r14,%r8), %xmm3       # A[i,j,k]
    addsd   %xmm3, %xmm3            # xmm3 = 2*A[i,j,k]
    subsd   %xmm3, %xmm6            # xmm6 = D_i

    # Sum all D's
    addsd   %xmm1, %xmm4            # xmm4 = D_k + D_j
    addsd   %xmm6, %xmm4            # xmm4 = D_k + D_j + D_i

    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    movsd   (%r14,%r8), %xmm3       # A[i,j,k]
    mulsd   %xmm0, %xmm4            # xmm4 = 0.125 * sum
    addsd   %xmm4, %xmm3            # xmm3 = result
    movsd   %xmm3, (%r15,%r8)       # Store to B

    # Increment k
    addq    $1, %rax
    cmpq    %r9, %rax
    jle     .Lk_loop1

    # Next j
    addq    $1, %rbx
    cmpq    %r9, %rbx
    jle     .Lj_loop1

    # Next i
    addq    $1, %rbp
    cmpq    %r9, %rbp
    jle     .Li_loop1

    # Phase 2: A[i,j,k] = B[i,j,k] + 0.125*(D_i + D_j + D_k)
    movq    $1, %rbp        # i = 1
.Li_loop2:
    movq    $1, %rbx        # j = 1
.Lj_loop2:
    movq    $1, %rax        # k = 1
.Lk_loop2:
    # Compute byte offset
    movq    %rbp, %r8
    imulq   %r11, %r8       # r8 = i * 8nn
    movq    %rbx, %rcx
    imulq   %r10, %rcx      # rcx = j * 8n
    addq    %rcx, %r8       # r8 = i*8nn + j*8n
    movq    %rax, %rcx
    salq    $3, %rcx        # rcx = k * 8
    addq    %rcx, %r8       # r8 = total offset in bytes

    # D_k: B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1]
    movsd   8(%r15,%r8), %xmm1      # B[i,j,k+1]
    subq    $8, %r8
    movsd   (%r15,%r8), %xmm2       # B[i,j,k-1]
    addq    $8, %r8
    addsd   %xmm2, %xmm1            # xmm1 = B[i,j,k+1] + B[i,j,k-1]
    movsd   (%r15,%r8), %xmm3       # B[i,j,k]
    addsd   %xmm3, %xmm3            # xmm3 = 2*B[i,j,k]
    subsd   %xmm3, %xmm1            # xmm1 = D_k

    # D_j: B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k]
    leaq    (%r8,%r10), %r9         # r9 = offset + 8n
    movsd   (%r15,%r9), %xmm4       # B[i,j+1,k]
    leaq    (%r8,%r10), %r9
    subq    %r10, %r9               # r9 = offset - 8n
    movsd   (%r15,%r9), %xmm5       # B[i,j-1,k]
    addsd   %xmm5, %xmm4            # xmm4 = B[i,j+1,k] + B[i,j-1,k]
    movsd   (%r15,%r8), %xmm3       # B[i,j,k]
    addsd   %xmm3, %xmm3            # xmm3 = 2*B[i,j,k]
    subsd   %xmm3, %xmm4            # xmm4 = D_j

    # D_i: B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k]
    leaq    (%r8,%r11), %r9         # r9 = offset + 8nn
    movsd   (%r15,%r9), %xmm6       # B[i+1,j,k]
    leaq    (%r8,%r11), %r9
    subq    %r11, %r9               # r9 = offset - 8nn
    movsd   (%r15,%r9), %xmm7       # B[i-1,j,k]
    addsd   %xmm7, %xmm6            # xmm6 = B[i+1,j,k] + B[i-1,j,k]
    movsd   (%r15,%r8), %xmm3       # B[i,j,k]
    addsd   %xmm3, %xmm3            # xmm3 = 2*B[i,j,k]
    subsd   %xmm3, %xmm6            # xmm6 = D_i

    # Sum all D's
    addsd   %xmm1, %xmm4            # xmm4 = D_k + D_j
    addsd   %xmm6, %xmm4            # xmm4 = D_k + D_j + D_i

    # A[i,j,k] = B[i,j,k] + 0.125 * sum
    movsd   (%r15,%r8), %xmm3       # B[i,j,k]
    mulsd   %xmm0, %xmm4            # xmm4 = 0.125 * sum
    addsd   %xmm4, %xmm3            # xmm3 = result
    movsd   %xmm3, (%r14,%r8)       # Store to A

    # Increment k
    addq    $1, %rax
    cmpq    %r9, %rax
    jle     .Lk_loop2

    # Next j
    addq    $1, %rbx
    cmpq    %r9, %rbx
    jle     .Lj_loop2

    # Next i
    addq    $1, %rbp
    cmpq    %r9, %rbp
    jle     .Li_loop2

    # Next time step
    decq    %r12
    jne     .Ltime_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
