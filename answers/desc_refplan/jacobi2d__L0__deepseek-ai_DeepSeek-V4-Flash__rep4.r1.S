.globl jacobi2d

.text

.align 16
.Lscale:
    .double 0.2, 0.2, 0.2, 0.2

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# We perform tsteps iterations, each with two half-steps:
#   B = stencil(A)
#   A = stencil(B)

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # load 0.2 into ymm15
    vbroadcastsd .Lscale(%rip), %ymm15

    # 2*tsteps half-steps
    addq %rdi, %rdi              # rdi = 2*tsteps

    # store 8*n in r13
    leaq (, %rsi, 8), %r13       # r13 = 8*n

.Lhalfstep_loop:
    # initialize row pointers for i=1
    # r10 = source row 1
    # r11 = source row 0
    # r12 = source row 2
    # r14 = dest row 1
    movq %rdx, %r10
    addq %r13, %r10              # r10 = A+8*n  (row 1)
    movq %rdx, %r11              # r11 = A      (row 0)
    movq %r10, %r12
    addq %r13, %r12              # r12 = A+16*n (row 2)
    movq %rcx, %r14
    addq %r13, %r14              # r14 = B+8*n

    # row index i = 1
    movq $1, %r8

    # while i < n-1
    movq %rsi, %r15
    subq $1, %r15                # r15 = n-1

.Lrow_loop:
    cmpq %r15, %r8
    jge .Lrows_done

    # compute vector loop bound: 1 + ((n-2) & -4)
    movq %rsi, %rbx
    subq $2, %rbx                # n-2
    andq $-4, %rbx               # (n-2)&-4
    addq $1, %rbx                # vector end

    # vector loop
    movq $1, %r9                 # j = 1
    cmpq %rbx, %r9
    jge .Lscalar_start

.Lvector_loop:
    # load 4 doubles from source row i, columns j..j+3
    vmovupd (%r10, %r9, 8), %ymm0     # center
    vmovupd -8(%r10, %r9, 8), %ymm1   # left
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10, %r9, 8), %ymm1    # right
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r11, %r9, 8), %ymm1     # row i-1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r12, %r9, 8), %ymm1     # row i+1
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r9, 8)     # store to dest

    addq $4, %r9
    cmpq %rbx, %r9
    jl .Lvector_loop

.Lscalar_start:
    # scalar loop from j = vector_end to n-2
    movq %rbx, %r9                # j = vector_end
    movq %rsi, %rbx
    subq $1, %rbx                 # rbx = n-1

.Lscalar_loop:
    cmpq %rbx, %r9
    jge .Lnext_row

    vmovsd (%r10, %r9, 8), %xmm0
    vmovsd -8(%r10, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r10, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r11, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r12, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r14, %r9, 8)

    incq %r9
    jmp .Lscalar_loop

.Lnext_row:
    # advance row pointers by 8*n
    addq %r13, %r10
    addq %r13, %r11
    addq %r13, %r12
    addq %r13, %r14
    incq %r8
    jmp .Lrow_loop

.Lrows_done:
    # swap source and destination
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalfstep_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
