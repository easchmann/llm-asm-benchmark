    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move args to callee-saved registers (safe across loop)
    movq %rdi, %r13          # r13 = n
    movq %rsi, %r14          # r14 = L
    movq %rdx, %r15          # r15 = x
    movq %rcx, %rbx          # rbx = y

    # Initialize row index i = 0
    xorq %rbp, %rbp          # rbp = i (row index)

.Lrow_loop:
    # Check i < n
    cmpq %r13, %rbp
    jge .Ldone

    # Compute offset of row i in L: i*n + 0
    movq %rbp, %rax
    imulq %r13, %rax         # rax = i*n
    leaq (%r14,%rax,8), %r12 # r12 = &L[i][0] (ptr to row start)

    # We accumulate the dot product in xmm0 (double)
    xorpd %xmm0, %xmm0

    # Inner loop over j = 0 .. i
    xorq %rcx, %rcx          # j = 0
.Lcol_loop:
    cmpq %rbp, %rcx
    jg .Lrow_done

    # element = L[i][j] * x[j]
    movsd (%r12,%rcx,8), %xmm1   # load L[i][j]
    mulsd (%r15,%rcx,8), %xmm1   # multiply by x[j]
    addsd %xmm1, %xmm0           # accumulate

    incq %rcx
    jmp .Lcol_loop

.Lrow_done:
    # Store result y[i]
    movsd %xmm0, (%rbx,%rbp,8)

    incq %rbp
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size trmv, .-trmv
