    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    pushq %rbp
    movq %rsp, %rbp

    # n in rdi, keep it in r8 for loop control
    movq %rdi, %r8

    # Loop over rows i from 0 to n-1
    xorq %r9, %r9                  # i = 0
.Lrow_loop:
    cmpq %r8, %r9
    jge .Ldone

    # Compute y[i] = sum_{j=0..i} L[i][j] * x[j]
    # We'll accumulate in xmm0
    vxorpd %xmm0, %xmm0, %xmm0    # sum = 0

    # Address of L[i][0]: L + i*n + j
    # n = r8, i = r9
    # index offset = i * n + j
    movq %r8, %rax
    imulq %r9, %rax               # rax = i * n
    leaq (%rsi,%rax,8), %r10      # r10 = &L[i][0]

    # Address of x[0]
    movq %rdx, %r11

    # Inner loop j = 0 .. i
    xorq %r12, %r12               # j = 0
.Linner_loop:
    cmpq %r9, %r12
    jg .Linner_done

    # Load L[i][j] and x[j], multiply, add to sum
    movsd (%r10,%r12,8), %xmm1    # L[i][j]
    mulsd (%r11,%r12,8), %xmm1    # L[i][j] * x[j]
    addsd %xmm1, %xmm0            # sum +=

    incq %r12
    jmp .Linner_loop

.Linner_done:
    # Store y[i]
    movsd %xmm0, (%rcx,%r9,8)
    incq %r9
    jmp .Lrow_loop

.Ldone:
    popq %rbp
    ret
    .size trmv, .-trmv
