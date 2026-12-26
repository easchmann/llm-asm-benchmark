# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

.text
.globl scal
.type scal, @function
scal:
    # rdi = n
    # xmm0 = a
    # rsi = x

    movq %rdi, %rax        # rax = n (loop counter)
    movq %rsi, %r8         # r8 = current pointer to x

    # Handle odd n
    testq $1, %rax
    jne .Lodd

    # If n is even, skip to the vector loop check
    jmp .Lcheck

.Lodd:
    # Process one scalar element
    movq (%r8), %xmm1
    mulsd %xmm0, %xmm1
    movq %xmm1, (%r8)
    addq $8, %r8
    subq $1, %rax

.Lcheck:
    # Check if any elements remain
    cmpq $0, %rax
    je .Lend

.Lloop:
    # Main vector loop: process 2 doubles at a time
    movupd (%r8), %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%r8)
    addq $16, %r8
    subq $2, %rax
    cmpq $0, %rax
    jg .Lloop

.Lend:
    ret
.size scal, .-scal
