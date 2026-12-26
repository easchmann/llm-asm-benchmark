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
    
    # n*n and n*n*8
    movq %r11, %r15          # r15 = n
    imulq %r11, %r15         # r15 = n*n
    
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
    leaq (%r9,%rax,8), %rdi   # ptrA = A + (i*n*n + j*n)*8
    leaq (%rcx,%rax,8), %rdx   # ptrB = B + (i*n*n + j*n)*8

    # k loop: k = 1 to n-2
    movq $1, %rax             # k index
    movq %r14, %r13           # max k = n-2

.Lk_loop1:
    cmpq %r13, %rax
    jg .Lnext_j1

    # Vectorized: process 4 elements at a time if possible
    movq %rax, %rcx
    leaq 3(%rcx), %r8         # r8 = k+3
    cmpq %r13, %r8
    jg .Lscalar_k1

    # Vectorized path: process k..k+3
    # Address computations in bytes
    movq %rcx, %r9
    imulq $8, %r9, %r9        # k*8 byte offset within row
    
    # Row pointers for j, j-1, j+1
    movq %rbx, %r10
    imulq $8, %r10, %r10      # n*8 bytes per row
    movq %rsi, %r11
    imulq %rbx, %r11          # j*n
    imulq $8, %r11, %r11      # j*n*8 bytes offset within plane
    
    # A base pointers for i, i-1, i+1 planes
    movq %r8, %r12            # save k+3 temporarily
    movq %r15, %r8
    imulq $8, %r8, %r8        # n*n*8 bytes per plane
    movq %rax, %rcx
    imulq $8, %rcx, %rcx      # k*8
    
    # A[i,j,k..k+3] base
    leaq (%rdi,%rcx), %r9     # A + (i*n*n + j*n + k)*8 = ptrA + k*8
    
    # k dimension: A[k-1], A[k], A[k+1]
    leaq -8(%r9), %r10        # ptrA + (k-1)*8
    leaq 8(%r9), %r11         # ptrA + (k+1)*8
    
    vmovupd (%r10), %ymm0     # A[k-1..k+2]
    vmovupd (%r9), %ymm1      # A[k..k+3]
    vmovupd (%r11), %ymm2     # A[k+1..k+4]
    
    # Second difference along k: A[k+1] - 2*A[k] + A[k-1]
    vaddpd %ymm0, %ymm2, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    
    # j dimension
    movq %rsi, %r10
    imulq %rbx, %r10          # j*n
    imulq $8, %r10, %r10      # j*n*8
    movq %rcx, %r11           # k*8
    movq %r10, %r8
    addq %r11, %r8            # (j*n + k)*8
    leaq (%rdi,%r8), %r12     # A + (i*n*n + j*n + k)*8
    
    movq %rbx, %r8
    imulq $8, %r8, %r8        # n*8
    movq %r8, %r9
    negq %r9                  # -n*8
    leaq (%r12,%r9), %r10     # A + ((j-1)*n + k)*8
    addq %r8, %r12            # A + ((j+1)*n + k)*8
    
    vmovupd (%r10), %ymm0     # A[j-1, k..k+3]
    vmovupd (%r12), %ymm2     # A[j+1, k..k+3]
    # Need A[j, k..k+3] again
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10
    movq %rcx, %r11
    addq %r10, %r11
    leaq (%rdi,%r11), %r12    # A + (i*n*n + j*n + k)*8
    vmovupd (%r12), %ymm1     # A[j, k..k+3]
    
    vaddpd %ymm0, %ymm2, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    
    # i dimension
    movq %r15, %r8
    imulq $8, %r8, %r8        # n*n*8
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10      # j*n*8
    movq %rcx, %r11           # k*8
    addq %r10, %r11           # (j*n + k)*8
    movq %r11, %r12
    addq %r8, %r12            # (n*n + j*n + k)*8
    leaq (%rdi,%r12), %r9     # A + ((i+1)*n*n + j*n + k)*8
    movq %r11, %r12
    subq %r8, %r12            # (-n*n + j*n + k)*8
    leaq (%rdi,%r12), %r10    # A + ((i-1)*n*n + j*n + k)*8
    leaq (%rdi,%r11), %r12    # A + (i*n*n + j*n + k)*8
    
    vmovupd (%r10), %ymm0     # A[i-1, j, k..k+3]
    vmovupd (%r12), %ymm1     # A[i, j, k..k+3]
    vmovupd (%r9), %ymm2      # A[i+1, j, k..k+3]
    
    vaddpd %ymm0, %ymm2, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5
    vmulpd %ymm15, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm3
    
    # B = A + diff
    vmovupd (%r12), %ymm6     # A current
    vaddpd %ymm6, %ymm3, %ymm7
    
    # Store to B
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10
    movq %rcx, %r11
    addq %r10, %r11
    leaq (%rdx,%r11), %r8     # ptrB + (j*n + k)*8
    vmovupd %ymm7, (%r8)
    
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
    
    # k-1, k, k+1
    leaq (%rdi,%r8), %r11     # A + (i*n*n + j*n + k)*8
    movq %r8, %r9
    subq $8, %r9
    leaq (%rdi,%r9), %r9      # A + (i*n*n + j*n + k-1)*8
    movq %r8, %r10
    addq $8, %r10
    leaq (%rdi,%r10), %r10    # A + (i*n*n + j*n + k+1)*8
    
    movsd (%r9), %xmm0
    movsd (%r11), %xmm1
    movsd (%r10), %xmm2
    
    vaddsd %xmm0, %xmm2, %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vmovsd .Lconst_125(%rip), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    
    # j dimension
    movq %rbx, %r8
    imulq $8, %r8, %r8        # n*8
    movq %rcx, %r9
    imulq $8, %r9, %r9        # k*8
    
    # A[j-1]
    movq %rsi, %r10
    decq %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10
    addq %r9, %r10
    leaq (%rdi,%r10), %r10
    
    # A[j]
    movq %rsi, %r11
    imulq %rbx, %r11
    imulq $8, %r11, %r11
    addq %r9, %r11
    leaq (%rdi,%r11), %r11
    
    # A[j+1]
    movq %rsi, %r12
    incq %r12
    imulq %rbx, %r12
    imulq $8, %r12, %r12
    addq %r9, %r12
    leaq (%rdi,%r12), %r12
    
    movsd (%r10), %xmm0
    movsd (%r11), %xmm1
    movsd (%r12), %xmm2
    
    vaddsd %xmm0, %xmm2, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd .Lconst_125(%rip), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    
    # i dimension
    movq %r15, %r8
    imulq $8, %r8, %r8        # n*n*8
    
    # A[i-1]
    movq %r8, %r9
    negq %r9
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10      # j*n*8
    movq %rcx, %r11
    imulq $8, %r11, %r11      # k*8
    addq %r10, %r11
    addq %r9, %r11
    leaq (%rdi,%r11), %r9     # A + ((i-1)*n*n + j*n + k)*8
    
    # A[i]
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10      # j*n*8
    movq %rcx, %r11
    imulq $8, %r11, %r11      # k*8
    addq %r10, %r11
    leaq (%rdi,%r11), %r10    # A + (i*n*n + j*n + k)*8
    
    # A[i+1]
    movq %rsi, %r12
    imulq %rbx, %r12
    imulq $8, %r12, %r12      # j*n*8
    movq %rcx, %r13
    imulq $8, %r13, %r13      # k*8
    addq %r12, %r13
    addq %r8, %r13
    leaq (%rdi,%r13), %r11    # A + ((i+1)*n*n + j*n + k)*8
    
    movsd (%r9), %xmm0
    movsd (%r10), %xmm1
    movsd (%r11), %xmm2
    
    vaddsd %xmm0, %xmm2, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd .Lconst_125(%rip), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    
    # B = A + diff
    movsd (%r10), %xmm0
    vaddsd %xmm0, %xmm3, %xmm0
    
    # Store to B
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10      # j*n*8
    movq %rcx, %r11
    imulq $8, %r11, %r11      # k*8
    addq %r10, %r11
    leaq (%rdx,%r11), %r8     # B + (j*n + k)*8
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
    leaq (%r12,%rax,8), %r9   # A (now actually B)
    leaq (%r13,%rax,8), %rcx   # B (now actually A)

    # j loop
    movq $1, %rsi
.Lj_loop2:
    cmpq %rbx, %rsi
    jge .Lnext_i2

    movq %rsi, %rax
    imulq %rbx, %rax
    leaq (%r9,%rax,8), %rdi   # ptrA (actually B)
    leaq (%rcx,%rax,8), %rdx   # ptrB (actually A)

    # k loop
    movq $1, %rax
    movq %r14, %r13

.Lk_loop2:
    cmpq %r13, %rax
    jg .Lnext_j2

    # Vectorized by 4 like phase 1, but with A/B swapped
    movq %rax, %rcx
    leaq 3(%rcx), %r8
    cmpq %r13, %r8
    jg .Lscalar_k2

    # Vectorized path
    movq %rcx, %r9
    imulq $8, %r9, %r9        # k*8
    
    # k dimension
    leaq (%rdi,%r9), %r10     # B + (i*n*n + j*n + k)*8
    leaq -8(%r10), %r11       # B + (i*n*n + j*n + k-1)*8
    leaq 8(%r10), %r12        # B + (i*n*n + j*n + k+1)*8
    
    vmovupd (%r11), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd (%r12), %ymm2
    
    vaddpd %ymm0, %ymm2, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    
    # j dimension
    movq %rbx, %r8
    imulq $8, %r8, %r8        # n*8
    
    movq %rsi, %r10
    decq %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10
    addq %r9, %r10
    leaq (%rdi,%r10), %r10    # B + ((j-1)*n + k)*8
    
    movq %rsi, %r11
    imulq %rbx, %r11
    imulq $8, %r11, %r11
    addq %r9, %r11
    leaq (%rdi,%r11), %r11    # B + (j*n + k)*8
    
    movq %rsi, %r12
    incq %r12
    imulq %rbx, %r12
    imulq $8, %r12, %r12
    addq %r9, %r12
    leaq (%rdi,%r12), %r12    # B + ((j+1)*n + k)*8
    
    vmovupd (%r10), %ymm0
    vmovupd (%r11), %ymm1
    vmovupd (%r12), %ymm2
    
    vaddpd %ymm0, %ymm2, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    
    # i dimension
    movq %r15, %r8
    imulq $8, %r8, %r8        # n*n*8
    
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10      # j*n*8
    movq %r9, %r11
    addq %r10, %r11
    
    movq %r11, %r12
    subq %r8, %r12
    leaq (%rdi,%r12), %r10    # B + ((i-1)*n*n + j*n + k)*8
    
    leaq (%rdi,%r11), %r12    # B + (i*n*n + j*n + k)*8
    
    movq %r11, %r9
    addq %r8, %r9
    leaq (%rdi,%r9), %r9      # B + ((i+1)*n*n + j*n + k)*8
    
    vmovupd (%r10), %ymm0
    vmovupd (%r12), %ymm1
    vmovupd (%r9), %ymm2
    
    vaddpd %ymm0, %ymm2, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5
    vmulpd %ymm15, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm3
    
    # A = B + diff
    vmovupd (%r12), %ymm6
    vaddpd %ymm6, %ymm3, %ymm7
    
    # Store to A (which is rdx)
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10
    movq %rcx, %r11
    imulq $8, %r11, %r11
    addq %r10, %r11
    leaq (%rdx,%r11), %r8
    vmovupd %ymm7, (%r8)
    
    addq $4, %rax
    jmp .Lk_loop2

.Lscalar_k2:
    # Scalar k loop for phase 2
    movq %rax, %rcx
.Lscalar_k_loop2:
    cmpq %r13, %rcx
    jg .Lnext_j2
    
    movq %rcx, %r8
    imulq $8, %r8, %r8        # k*8
    
    # k dimension
    leaq (%rdi,%r8), %r11
    movq %r8, %r9
    subq $8, %r9
    leaq (%rdi,%r9), %r9
    movq %r8, %r10
    addq $8, %r10
    leaq (%rdi,%r10), %r10
    
    movsd (%r9), %xmm0
    movsd (%r11), %xmm1
    movsd (%r10), %xmm2
    
    vaddsd %xmm0, %xmm2, %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vmovsd .Lconst_125(%rip), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    
    # j dimension
    movq %rbx, %r8
    imulq $8, %r8, %r8        # n*8
    movq %rcx, %r9
    imulq $8, %r9, %r9        # k*8
    
    movq %rsi, %r10
    decq %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10
    addq %r9, %r10
    leaq (%rdi,%r10), %r10
    
    movq %rsi, %r11
    imulq %rbx, %r11
    imulq $8, %r11, %r11
    addq %r9, %r11
    leaq (%rdi,%r11), %r11
    
    movq %rsi, %r12
    incq %r12
    imulq %rbx, %r12
    imulq $8, %r12, %r12
    addq %r9, %r12
    leaq (%rdi,%r12), %r12
    
    movsd (%r10), %xmm0
    movsd (%r11), %xmm1
    movsd (%r12), %xmm2
    
    vaddsd %xmm0, %xmm2, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd .Lconst_125(%rip), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    
    # i dimension
    movq %r15, %r8
    imulq $8, %r8, %r8        # n*n*8
    
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10      # j*n*8
    movq %rcx, %r11
    imulq $8, %r11, %r11      # k*8
    addq %r10, %r11
    
    movq %r11, %r12
    subq %r8, %r12
    leaq (%rdi,%r12), %r10    # B + ((i-1)*n*n + j*n + k)*8
    
    leaq (%rdi,%r11), %r12    # B + (i*n*n + j*n + k)*8
    
    movq %r11, %r9
    addq %r8, %r9
    leaq (%rdi,%r9), %r9      # B + ((i+1)*n*n + j*n + k)*8
    
    movsd (%r10), %xmm0
    movsd (%r12), %xmm1
    movsd (%r9), %xmm2
    
    vaddsd %xmm0, %xmm2, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd .Lconst_125(%rip), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    
    # A = B + diff
    movsd (%r12), %xmm0
    vaddsd %xmm0, %xmm3, %xmm0
    
    # Store to A (rdx)
    movq %rsi, %r10
    imulq %rbx, %r10
    imulq $8, %r10, %r10
    movq %rcx, %r11
    imulq $8, %r11, %r11
    addq %r10, %r11
    leaq (%rdx,%r11), %r8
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
    # swap back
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
