.section .rodata
.align 8
const_125:
    .double 0.125

.text
.globl heat3d
heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12    # tsteps
    movq %rsi, %r13    # n
    movq %rdx, %r14    # A
    movq %rcx, %r15    # B

    # Compute i_stride = n * n ; j_stride = n ; n-2
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx    # i_stride = n*n
    movq %r13, %rbp    # j_stride = n
    movq %r13, %r8
    subq $2, %r8       # n-2 (loop bound)

    # Outer loop over tsteps
.Ltloop:
    # Phase 1: B = stencil(A)
    movq $1, %r9       # i = 1
    cmpq %r8, %r9
    jg .Lend_i1

.Li_loop1:
    # i_offset = i * i_stride
    movq %r9, %rax
    imulq %rbx, %rax
    movq %rax, %rcx    # save i_offset

    movq $1, %r10      # j = 1
    cmpq %r8, %r10
    jg .Lend_j1

.Lj_loop1:
    # base_offset = i_offset + j * j_stride
    movq %r10, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    movq %rax, %rdx    # base_offset

    movq $1, %r11      # k = 1
    cmpq %r8, %r11
    jg .Lend_k1

.Lk_loop1:
    # index = base_offset + k
    leaq (%rdx,%r11), %rax

    # Load A[i-1,j,k], A[i,j,k], A[i+1,j,k]
    movsd (%r14,%rax,8), %xmm0      # center
    movq %rax, %rcx
    subq %rbx, %rcx
    movsd (%r14,%rcx,8), %xmm1      # i-1
    movq %rax, %rcx
    addq %rbx, %rcx
    movsd (%r14,%rcx,8), %xmm2      # i+1

    # Load A[i,j-1,k], A[i,j+1,k]
    movq %rax, %rcx
    subq %rbp, %rcx
    movsd (%r14,%rcx,8), %xmm3      # j-1
    movq %rax, %rcx
    addq %rbp, %rcx
    movsd (%r14,%rcx,8), %xmm4      # j+1

    # Load A[i,j,k-1], A[i,j,k+1]
    leaq -1(%rax), %rcx
    movsd (%r14,%rcx,8), %xmm5      # k-1
    leaq 1(%rax), %rcx
    movsd (%r14,%rcx,8), %xmm6      # k+1

    # Compute 0.125*(sum of six neighbors) + 0.25*center
    vaddsd %xmm2, %xmm1, %xmm7      # (i+1)+(i-1)
    vaddsd %xmm4, %xmm3, %xmm8      # (j+1)+(j-1)
    vaddsd %xmm6, %xmm5, %xmm9      # (k+1)+(k-1)
    vaddsd %xmm8, %xmm7, %xmm7      # first two sums
    vaddsd %xmm9, %xmm7, %xmm7      # sum of six
    vaddsd %xmm0, %xmm7, %xmm7      # + center
    vaddsd %xmm0, %xmm7, %xmm7      # + center again
    vmulsd const_125(%rip), %xmm7, %xmm7

    # Store to B[index]
    movsd %xmm7, (%r15,%rax,8)

    incq %r11
    cmpq %r8, %r11
    jle .Lk_loop1
.Lend_k1:
    incq %r10
    cmpq %r8, %r10
    jle .Lj_loop1
.Lend_j1:
    incq %r9
    cmpq %r8, %r9
    jle .Li_loop1
.Lend_i1:

    # Phase 2: A = stencil(B)
    movq $1, %r9       # i = 1
    cmpq %r8, %r9
    jg .Lend_i2

.Li_loop2:
    # i_offset = i * i_stride
    movq %r9, %rax
    imulq %rbx, %rax
    movq %rax, %rcx

    movq $1, %r10      # j = 1
    cmpq %r8, %r10
    jg .Lend_j2

.Lj_loop2:
    # base_offset = i_offset + j * j_stride
    movq %r10, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    movq %rax, %rdx

    movq $1, %r11      # k = 1
    cmpq %r8, %r11
    jg .Lend_k2

.Lk_loop2:
    # index = base_offset + k
    leaq (%rdx,%r11), %rax

    # Load B[i-1,j,k], B[i,j,k], B[i+1,j,k]
    movsd (%r15,%rax,8), %xmm0      # center
    movq %rax, %rcx
    subq %rbx, %rcx
    movsd (%r15,%rcx,8), %xmm1      # i-1
    movq %rax, %rcx
    addq %rbx, %rcx
    movsd (%r15,%rcx,8), %xmm2      # i+1

    # Load B[i,j-1,k], B[i,j+1,k]
    movq %rax, %rcx
    subq %rbp, %rcx
    movsd (%r15,%rcx,8), %xmm3      # j-1
    movq %rax, %rcx
    addq %rbp, %rcx
    movsd (%r15,%rcx,8), %xmm4      # j+1

    # Load B[i,j,k-1], B[i,j,k+1]
    leaq -1(%rax), %rcx
    movsd (%r15,%rcx,8), %xmm5      # k-1
    leaq 1(%rax), %rcx
    movsd (%r15,%rcx,8), %xmm6      # k+1

    # Compute 0.125*(sum of six neighbors) + 0.25*center
    vaddsd %xmm2, %xmm1, %xmm7
    vaddsd %xmm4, %xmm3, %xmm8
    vaddsd %xmm6, %xmm5, %xmm9
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm9, %xmm7, %xmm7
    vaddsd %xmm0, %xmm7, %xmm7      # + center
    vaddsd %xmm0, %xmm7, %xmm7      # + center again
    vmulsd const_125(%rip), %xmm7, %xmm7

    # Store to A[index]
    movsd %xmm7, (%r14,%rax,8)

    incq %r11
    cmpq %r8, %r11
    jle .Lk_loop2
.Lend_k2:
    incq %r10
    cmpq %r8, %r10
    jle .Lj_loop2
.Lend_j2:
    incq %r9
    cmpq %r8, %r9
    jle .Li_loop2
.Lend_i2:

    # Decrement tsteps and loop
    decq %r12
    jnz .Ltloop

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
