    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq %rdi, %r10          # r10 = tsteps
    movq %rsi, %r11          # r11 = n
    movq %rdx, %r12          # r12 = A
    movq %rcx, %r13          # r13 = B

    # Precompute constants
    leaq -2(%r11), %r14      # r14 = n-2 (interior count per dim)
    movq %r11, %rbx          # rbx = n
    imulq %r11, %r11         # r11 = n*n
    movq %r11, %r15          # r15 = n*n

    # Constant 0.125
    .section .rodata
    .align 32
.Lconst_125:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
    .text

    vmovupd .Lconst_125(%rip), %ymm15   # ymm15 = {0.125, 0.125, 0.125, 0.125}

    # Main time loop
.Ltstep:
    testq %r10, %r10
    jz .Ldone
    decq %r10

    # Phase 1: compute B from A
    # i loop: i = 1 to n-2
    movq $1, %r8
.Li_loop1:
    cmpq %rbx, %r8
    jge .Lphase2_start

    # i offset = i * n*n
    movq %r8, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %r9   # r9 = A + i*n*n*8
    leaq (%r13,%rax,8), %rcx   # rcx = B + i*n*n*8

    # j loop: j = 1 to n-2
    movq $1, %rsi
.Lj_loop1:
    cmpq %rbx, %rsi
    jge .Lnext_i1

    # offset = j*n
    movq %rsi, %rax
    imulq %rbx, %rax
    leaq (%r9,%rax,8), %rdi   # ptrA = A + (i*n*n + j*n)
    leaq (%rcx,%rax,8), %rdx   # ptrB = B + (i*n*n + j*n)

    # k loop: k = 1 to n-2 (vectorized by 4)
    movq $1, %rax             # k index
    movq %r14, %r13           # max k = n-2

.Lk_loop1:
    cmpq %r13, %rax
    jg .Lnext_j1

    # Check if we can process 4 elements at once
    leaq -3(%r13), %r11       # max k for vector = n-5
    cmpq %r11, %rax
    jg .Lscalar_k1

    # Vectorized: process k..k+3
    leaq -1(%rax), %rcx       # k-1
    leaq 1(%rax), %r8         # k+1

    # Addresses
    leaq (%rdi,%rax,8), %r9   # ptrA + k*8
    leaq (%rdi,%rcx,8), %r10  # ptrA + (k-1)*8
    leaq (%rdi,%r8,8), %r11   # ptrA + (k+1)*8

    vmovupd (%r10), %ymm0     # A[k-1 .. k+2]
    vmovupd (%r9), %ymm1      # A[k .. k+3]
    vmovupd (%r11), %ymm2     # A[k+1 .. k+4]

    # Second difference along k: A[k+1] - 2*A[k] + A[k-1]
    vaddpd %ymm0, %ymm2, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3   # = A[k-1] + A[k+1] - 2*A[k]

    # Multiply by 0.125
    vmulpd %ymm15, %ymm3, %ymm3

    # Now add along j dimension
    # For 4 consecutive k, we need j-1 and j+1 rows
    # j offset = n
    movq %rbx, %r8            # n
    imulq $8, %r8, %r8        # n*8 bytes

    # A[j-1] and A[j+1] values
    leaq (%rdi,%rax,8), %r9   # ptrA + (j*n + k)*8
    movq %r8, %r10
    negq %r10
    leaq (%r10,%rax,8), %r10  # -n*8 + k*8
    addq %rdi, %r10           # A + ((j-1)*n + k)*8
    leaq (%r8,%rax,8), %r11   # n*8 + k*8
    addq %rdi, %r11           # A + ((j+1)*n + k)*8

    vmovupd (%r10), %ymm0     # A[(j-1),k..k+3]
    vmovupd (%r9), %ymm1      # A[j,k..k+3]
    vmovupd (%r11), %ymm2     # A[(j+1),k..k+3]

    vaddpd %ymm0, %ymm2, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4   # = A[j-1] + A[j+1] - 2*A[j]

    vmulpd %ymm15, %ymm4, %ymm4

    # Add to k-difference
    vaddpd %ymm3, %ymm4, %ymm3

    # Now add along i dimension
    # i offset = n*n
    movq %r15, %r8
    imulq $8, %r8, %r8        # n*n*8 bytes

    # A[i-1] and A[i+1] values
    movq %rax, %rcx
    imulq $8, %rcx, %rcx      # k*8
    movq %r8, %r10
    negq %r10
    leaq (%r10,%rcx), %r10    # -n*n*8 + k*8
    addq %rdi, %r10           # A + ((i-1)*n*n + j*n + k)*8
    leaq (%r8,%rcx), %r11     # n*n*8 + k*8
    addq %rdi, %r11           # A + ((i+1)*n*n + j*n + k)*8
    leaq (%rdi,%rcx), %r9     # A + (i*n*n + j*n + k)*8

    vmovupd (%r10), %ymm0     # A[(i-1),j,k..k+3]
    vmovupd (%r9), %ymm1      # A[i,j,k..k+3]
    vmovupd (%r11), %ymm2     # A[(i+1),j,k..k+3]

    vaddpd %ymm0, %ymm2, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5   # = A[i-1] + A[i+1] - 2*A[i]

    vmulpd %ymm15, %ymm5, %ymm5

    # Add to previous sum
    vaddpd %ymm3, %ymm5, %ymm3

    # B = A + 0.125 * (diff_k + diff_j + diff_i)
    vmovupd (%r9), %ymm6      # A current
    vaddpd %ymm6, %ymm3, %ymm7

    # Store to B
    leaq (%rdx,%rcx), %r8     # ptrB + k*8
    vmovupd %ymm7, (%r8)

    # Advance k by 4
    addq $4, %rax
    jmp .Lk_loop1

.Lscalar_k1:
    # Scalar k loop for remaining elements
    movq %rax, %rcx
.Lscalar_k_loop1:
    cmpq %r13, %rcx
    jg .Lnext_j1

    # Compute addresses
    movq %rcx, %r8
    imulq $8, %r8, %r8        # k*8

    # k-1 and k+1
    leaq (%rdi,%r8), %r11     # A + ((j*n + k))*8
    movq %r8, %r9
    subq $8, %r9
    addq %rdi, %r9            # A + ((j*n + k-1))*8
    movq %r8, %r10
    addq $8, %r10
    addq %rdi, %r10           # A + ((j*n + k+1))*8

    # Load A values
    movsd (%r9), %xmm0
    movsd (%r11), %xmm1
    movsd (%r10), %xmm2

    # k-diff
    vaddsd %xmm0, %xmm2, %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vmovsd .Lconst_125(%rip), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3

    # j-1 and j+1
    movq %rbx, %r8
    imulq $8, %r8, %r8        # n*8
    movq %rcx, %r9
    imulq $8, %r9, %r9        # k*8
    movq %r8, %r10
    negq %r10
    addq %r9, %r10
    addq %rdi, %r10           # A + ((j-1)*n + k)*8
    movq %r8, %r11
    addq %r9, %r11
    addq %rdi, %r11           # A + ((j+1)*n + k)*8
    movq %r9, %r12
    addq %rdi, %r12           # A + (j*n + k)*8

    movsd (%r10), %xmm0
    movsd (%r12), %xmm1
    movsd (%r11), %xmm2

    vaddsd %xmm0, %xmm2, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd .Lconst_125(%rip), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    # i-1 and i+1
    movq %r15, %r8
    imulq $8, %r8, %r8        # n*n*8
    movq %rcx, %r9
    imulq $8, %r9, %r9        # k*8
    movq %r8, %r10
    negq %r10
    addq %r9, %r10
    addq %rdi, %r10           # A + ((i-1)*n*n + j*n + k)*8
    movq %r8, %r11
    addq %r9, %r11
    addq %rdi, %r11           # A + ((i+1)*n*n + j*n + k)*8
    movq %r9, %r12
    addq %rdi, %r12           # A + (i*n*n + j*n + k)*8

    movsd (%r10), %xmm0
    movsd (%r12), %xmm1
    movsd (%r11), %xmm2

    vaddsd %xmm0, %xmm2, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd .Lconst_125(%rip), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    # B = A + diff
    movsd (%r12), %xmm0
    vaddsd %xmm0, %xmm3, %xmm0
    leaq (%rdx,%rcx,8), %r8
    movsd %xmm0, (%r8)

    incq %rcx
    jmp .Lscalar_k_loop1

.Lnext_j1:
    incq %rsi
    jmp .Lj_loop1

.Lnext_i1:
    incq %r8
    jmp .Li_loop1

.Lphase2_start:
    # Phase 2: compute A from B (swap A and B)
    movq %r13, %rsi          # temp
    movq %r12, %r13
    movq %rsi, %r12

    # i loop
    movq $1, %r8
.Li_loop2:
    cmpq %rbx, %r8
    jge .Lphase_done

    movq %r8, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %r9   # A
    leaq (%r13,%rax,8), %rcx   # B

    # j loop
    movq $1, %rsi
.Lj_loop2:
    cmpq %rbx, %rsi
    jge .Lnext_i2

    movq %rsi, %rax
    imulq %rbx, %rax
    leaq (%r9,%rax,8), %rdi   # ptrA
    leaq (%rcx,%rax,8), %rdx   # ptrB

    # k loop
    movq $1, %rax
    movq %r14, %r13

.Lk_loop2:
    cmpq %r13, %rax
    jg .Lnext_j2

    # Vectorized by 4 like phase 1, but with A/B swapped
    leaq -3(%r13), %r11
    cmpq %r11, %rax
    jg .Lscalar_k2

    leaq -1(%rax), %rcx
    leaq 1(%rax), %r8

    leaq (%rdi,%rax,8), %r9
    leaq (%rdi,%rcx,8), %r10
    leaq (%rdi,%r8,8), %r11

    vmovupd (%r10), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r11), %ymm2

    vaddpd %ymm0, %ymm2, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3

    movq %rbx, %r8
    imulq $8, %r8, %r8
    movq %rax, %r9
    imulq $8, %r9, %r9        # k*8
    leaq (%rdi,%r9), %r10     # A + (j*n + k)*8

    movq %r8, %r11
    negq %r11
    addq %r9, %r11
    addq %rdi, %r11           # A + ((j-1)*n + k)*8
    movq %r8, %r12
    addq %r9, %r12
    addq %rdi, %r12           # A + ((j+1)*n + k)*8

    vmovupd (%r11), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd (%r12), %ymm2

    vaddpd %ymm0, %ymm2, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3

    movq %r15, %r8
    imulq $8, %r8, %r8
    movq %rax, %rcx
    imulq $8, %rcx, %rcx

    movq %r8, %r10
    negq %r10
    addq %rcx, %r10
    addq %rdi, %r10           # A + ((i-1)*n*n + j*n + k)*8
    movq %r8, %r11
    addq %rcx, %r11
    addq %rdi, %r11           # A + ((i+1)*n*n + j*n + k)*8
    leaq (%rdi,%rcx), %r9     # A + (i*n*n + j*n + k)*8

    vmovupd (%r10), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r11), %ymm2

    vaddpd %ymm0, %ymm2, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5
    vmulpd %ymm15, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm3

    vmovupd (%r9), %ymm6
    vaddpd %ymm6, %ymm3, %ymm7
    leaq (%rdx,%rcx), %r8
    vmovupd %ymm7, (%r8)

    addq $4, %rax
    jmp .Lk_loop2

.Lscalar_k2:
    # scalar k loop for phase 2
    movq %rax, %rcx
.Lscalar_k_loop2:
    cmpq %r13, %rcx
    jg .Lnext_j2

    movq %rcx, %r8
    imulq $8, %r8, %r8

    leaq (%rdi,%r8), %r11     # A + (j*n + k)*8
    movq %r8, %r9
    subq $8, %r9
    addq %rdi, %r9            # A + (j*n + k-1)*8
    movq %r8, %r10
    addq $8, %r10
    addq %rdi, %r10           # A + (j*n + k+1)*8

    movsd (%r9), %xmm0
    movsd (%r11), %xmm1
    movsd (%r10), %xmm2

    vaddsd %xmm0, %xmm2, %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vmovsd .Lconst_125(%rip), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3

    movq %rbx, %r8
    imulq $8, %r8, %r8
    movq %rcx, %r9
    imulq $8, %r9, %r9
    movq %r8, %r10
    negq %r10
    addq %r9, %r10
    addq %rdi, %r10           # A + ((j-1)*n + k)*8
    movq %r8, %r11
    addq %r9, %r11
    addq %rdi, %r11           # A + ((j+1)*n + k)*8
    movq %r9, %r12
    addq %rdi, %r12           # A + (j*n + k)*8

    movsd (%r10), %xmm0
    movsd (%r12), %xmm1
    movsd (%r11), %xmm2

    vaddsd %xmm0, %xmm2, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd .Lconst_125(%rip), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    movq %r15, %r8
    imulq $8, %r8, %r8
    movq %rcx, %r9
    imulq $8, %r9, %r9
    movq %r8, %r10
    negq %r10
    addq %r9, %r10
    addq %rdi, %r10           # A + ((i-1)*n*n + j*n + k)*8
    movq %r8, %r11
    addq %r9, %r11
    addq %rdi, %r11           # A + ((i+1)*n*n + j*n + k)*8
    movq %r9, %r12
    addq %rdi, %r12           # A + (i*n*n + j*n + k)*8

    movsd (%r10), %xmm0
    movsd (%r12), %xmm1
    movsd (%r11), %xmm2

    vaddsd %xmm0, %xmm2, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd .Lconst_125(%rip), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    movsd (%r12), %xmm0
    vaddsd %xmm0, %xmm3, %xmm0
    leaq (%rdx,%rcx,8), %r8
    movsd %xmm0, (%r8)

    incq %rcx
    jmp .Lscalar_k_loop2

.Lnext_j2:
    incq %rsi
    jmp .Lj_loop2

.Lnext_i2:
    incq %r8
    jmp .Li_loop2

.Lphase_done:
    # swap back (not necessary but clean)
    movq %r13, %rsi
    movq %r12, %r13
    movq %rsi, %r12

    jmp .Ltstep

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size heat3d, .-heat3d
