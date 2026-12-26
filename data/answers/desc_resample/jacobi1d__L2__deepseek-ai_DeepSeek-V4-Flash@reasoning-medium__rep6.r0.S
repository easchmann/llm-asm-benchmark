    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    movq %rdi, %r8          # r8 = tsteps
    testq %r8, %r8
    jle .Lend               # if tsteps <= 0, return

    movq %rsi, %r9          # r9 = n
    subq $2, %r9            # r9 = n-2 (number of interior points)

    # Load constant 3.0 into xmm15 for division
    movsd .Lc_three(%rip), %xmm15

.Louter:
    # First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i=1..n-2
    movq $1, %rax           # i = 1
    movq %r9, %r10          # loop counter = n-2
.LB_loop:
    movsd -8(%rdx,%rax,8), %xmm0   # A[i-1]
    movsd (%rdx,%rax,8), %xmm1     # A[i]
    addsd %xmm0, %xmm1
    movsd 8(%rdx,%rax,8), %xmm0    # A[i+1]
    addsd %xmm0, %xmm1
    divsd %xmm15, %xmm1            # divide by 3.0
    movsd %xmm1, (%rcx,%rax,8)     # B[i]
    incq %rax
    decq %r10
    jnz .LB_loop

    # Second loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i=1..n-2
    movq $1, %rax
    movq %r9, %r10
.LA_loop:
    movsd -8(%rcx,%rax,8), %xmm0   # B[i-1]
    movsd (%rcx,%rax,8), %xmm1     # B[i]
    addsd %xmm0, %xmm1
    movsd 8(%rcx,%rax,8), %xmm0    # B[i+1]
    addsd %xmm0, %xmm1
    divsd %xmm15, %xmm1
    movsd %xmm1, (%rdx,%rax,8)     # A[i]
    incq %rax
    decq %r10
    jnz .LA_loop

    decq %r8
    jnz .Louter

.Lend:
    ret

    .section .rodata
    .align 8
.Lc_three:
    .double 3.0

    .size jacobi1d, .-jacobi1d
