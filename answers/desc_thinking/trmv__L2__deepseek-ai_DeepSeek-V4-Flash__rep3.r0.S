    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Prologue (not strictly needed, but safe)
    pushq %rbp
    movq  %rsp, %rbp

    # r8 = n
    movq %rdi, %r8

    # r9 = L (row pointer)
    movq %rsi, %r9

    # r10 = x
    movq %rdx, %r10

    # r11 = y
    movq %rcx, %r11

    # r12 = row index i
    xorq %r12, %r12

.Lrow_loop:
    # if i >= n, done
    cmpq %r8, %r12
    jge .Ldone

    # r13 = column index j
    xorq %r13, %r13

    # zero the accumulator for this row: ymm0 = 0
    vxorpd %ymm0, %ymm0, %ymm0

.Lcol_loop:
    # if j > i, skip this row
    cmpq %r12, %r13
    jg .Lnext_row

    # Load L[i*n + j] -- element (i, j)
    # Compute offset: i*n + j
    movq %r12, %rax
    imulq %r8, %rax
    addq %r13, %rax
    # pointer to L element
    leaq (%r9,%rax,8), %rax
    vmovsd (%rax), %xmm1

    # Load x[j]
    leaq (%r10,%r13,8), %rcx
    vmovsd (%rcx), %xmm2

    # multiply and add to accumulator
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    # next j
    incq %r13
    jmp .Lcol_loop

.Lnext_row:
    # store sum to y[i]
    leaq (%r11,%r12,8), %rax
    vmovsd %xmm0, (%rax)

    # next i
    incq %r12
    jmp .Lrow_loop

.Ldone:
    xorq %rax, %rax          # return value (optional)
    popq %rbp
    ret
    .size trmv, .-trmv
