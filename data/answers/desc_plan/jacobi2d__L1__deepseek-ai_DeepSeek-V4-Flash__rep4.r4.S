    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # rbp = tsteps
    movq %rsi, %rbx          # rbx = n
    movq %rdx, %r12          # r12 = A base
    movq %rcx, %r13          # r13 = B base

    # compute row byte stride = n * 8
    leaq (,%rbx,8), %r14     # r14 = n * 8

    # interior columns count = n - 2
    movq %rbx, %r15
    subq $2, %r15            # r15 = n - 2 (interior columns)

    # vector count = interior_cols & ~3
    movq %r15, %rax
    andq $-4, %rax           # rax = vec_cols (multiple of 4)

    movq %rax, %r10          # r10 = vec_cols
    # scalar tail count = interior_cols - vec_cols
    subq %r10, %r15          # r15 = tail_count (0..3)

    # for convenience, keep a 0.2 constant in xmm15
    movsd .LC0(%rip), %xmm15

    # tsteps loop
tstep_loop:
    testq %rbp, %rbp
    jz .Ldone
    decq %rbp

    # Phase 1: B from A
    # row i runs from 1 to n-2 inclusive => row_count = n-2
    movq $1, %r8             # r8 = row index i
.Lrow_loop_AB:
    movq %rbx, %rax
    subq $2, %rax            # n-2
    cmpq %rax, %r8
    jg .Lphase2

    # Compute base addresses for this row:
    # A_row = A + (i*n + 1)*8 ; B_row = B + (i*n + 1)*8
    movq %r8, %rcx
    imulq %rbx, %rcx         # i*n
    leaq 1(%rcx), %rcx       # i*n + 1
    shlq $3, %rcx            # *8

    leaq (%r12,%rcx), %r9    # r9 = A_row
    leaq (%r13,%rcx), %r11   # r11 = B_row

    # vector part: process vec_cols elements (multiple of 4)
    movq %r10, %rax
    testq %rax, %rax
    jz .Lscalar_AB

    # use rdx as column offset (in elements) for vector loop
    xorl %edx, %edx
.Lvec_AB:
    cmpq %rax, %rdx          # while offset < vec_cols
    jge .Lvec_AB_done

    # load current, left, right, up, down (4 doubles each)
    leaq (%r9,%rdx,8), %rsi  # &A[i][j]
    vmovupd (%rsi), %ymm0    # current
    vmovupd -8(%rsi), %ymm1  # left
    vmovupd 8(%rsi), %ymm2   # right
    
    # up: A[i-1][j] = A_row - row_stride
    movq %rsi, %rcx
    subq %r14, %rcx
    vmovupd (%rcx), %ymm3    # up
    
    # down: A[i+1][j] = A_row + row_stride
    addq %r14, %rsi
    vmovupd (%rsi), %ymm4    # down

    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    # store to B
    leaq (%r11,%rdx,8), %rsi
    vmovupd %ymm0, (%rsi)

    addq $4, %rdx
    jmp .Lvec_AB
.Lvec_AB_done:

    # scalar tail
.Lscalar_AB:
    movq %r15, %rax
    testq %rax, %rax
    jz .Lrow_done_AB

    # compute starting column offset for tail
    movq %r10, %rdx          # offset = vec_cols
.Lscalar_AB_loop:
    testq %rax, %rax
    jz .Lrow_done_AB

    leaq (%r9,%rdx,8), %rsi
    movsd (%rsi), %xmm0      # A[i][j]
    addsd -8(%rsi), %xmm0    # A[i][j-1]
    addsd 8(%rsi), %xmm0     # A[i][j+1]
    
    # up: A[i-1][j] = A_row - row_stride
    movq %rsi, %rcx
    subq %r14, %rcx
    addsd (%rcx), %xmm0      # A[i-1][j]
    
    # down: A[i+1][j] = A_row + row_stride
    addq %r14, %rsi
    addsd (%rsi), %xmm0      # A[i+1][j]
    
    mulsd %xmm15, %xmm0

    leaq (%r11,%rdx,8), %rsi
    movsd %xmm0, (%rsi)

    incq %rdx
    decq %rax
    jmp .Lscalar_AB_loop
.Lrow_done_AB:

    # next row
    incq %r8
    addq %r14, %r9
    addq %r14, %r11
    jmp .Lrow_loop_AB

.Lphase2:
    # Phase 2: A from B
    movq $1, %r8
.Lrow_loop_BA:
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jg .Ltstep_done

    # compute base addresses for this row
    movq %r8, %rcx
    imulq %rbx, %rcx
    leaq 1(%rcx), %rcx
    shlq $3, %rcx

    leaq (%r13,%rcx), %r9   # B_row
    leaq (%r12,%rcx), %r11  # A_row

    # vector part
    movq %r10, %rax
    testq %rax, %rax
    jz .Lscalar_BA

    xorl %edx, %edx
.Lvec_BA:
    cmpq %rax, %rdx
    jge .Lvec_BA_done

    leaq (%r9,%rdx,8), %rsi
    vmovupd (%rsi), %ymm0   # B[i][j]
    vmovupd -8(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    
    # up: B[i-1][j] = B_row - row_stride
    movq %rsi, %rcx
    subq %r14, %rcx
    vmovupd (%rcx), %ymm3   # B[i-1][j]
    
    # down: B[i+1][j] = B_row + row_stride
    addq %r14, %rsi
    vmovupd (%rsi), %ymm4   # B[i+1][j]

    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    leaq (%r11,%rdx,8), %rsi
    vmovupd %ymm0, (%rsi)

    addq $4, %rdx
    jmp .Lvec_BA
.Lvec_BA_done:

.Lscalar_BA:
    movq %r15, %rax
    testq %rax, %rax
    jz .Lrow_done_BA

    movq %r10, %rdx
.Lscalar_BA_loop:
    testq %rax, %rax
    jz .Lrow_done_BA

    leaq (%r9,%rdx,8), %rsi
    movsd (%rsi), %xmm0
    addsd -8(%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    
    # up: B[i-1][j] = B_row - row_stride
    movq %rsi, %rcx
    subq %r14, %rcx
    addsd (%rcx), %xmm0
    
    # down: B[i+1][j] = B_row + row_stride
    addq %r14, %rsi
    addsd (%rsi), %xmm0
    
    mulsd %xmm15, %xmm0

    leaq (%r11,%rdx,8), %rsi
    movsd %xmm0, (%rsi)

    incq %rdx
    decq %rax
    jmp .Lscalar_BA_loop
.Lrow_done_BA:

    incq %r8
    addq %r14, %r9
    addq %r14, %r11
    jmp .Lrow_loop_BA

.Ltstep_done:
    jmp tstep_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.LC0:
    .double 0.2

.Lend_jacobi2d:
.size jacobi2d, .Lend_jacobi2d - jacobi2d
