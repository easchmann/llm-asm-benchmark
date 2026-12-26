# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Function: double dot(long n, const double *x, const double *y)
#
# Arguments (System V AMD64 ABI):
#   rdi: n (long)
#   rsi: pointer to x
#   rdx: pointer to y
#
# Return value: xmm0 (double)

    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y

    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0

    # Get n into rax
    movq %rdi, %rax

    # Compute number of 2-double chunks: n / 2
    # And remainder: n % 2
    movq %rax, %rcx
    andq $1, %rcx        # rcx = n % 2
    shrq $1, %rax        # rax = n / 2

    # Now:
    # rax = number of 2-double chunks
    # rcx = 0 or 1 (whether there's a leftover single element)
    # rsi = pointer to x
    # rdx = pointer to y

    # Vector loop: process rax pairs of doubles
    testq %rax, %rax
    je .Lskip_vector

.Lvector_loop:
    # Load 2 doubles from x (16 bytes)
    movupd (%rsi), %xmm1
    # Load 2 doubles from y (16 bytes)
    movupd (%rdx), %xmm2
    # Multiply element-wise
    mulpd %xmm2, %xmm1
    # Add to accumulator
    addpd %xmm1, %xmm0
    # Advance pointers by 16 bytes (2 doubles)
    addq $16, %rsi
    addq $16, %rdx
    # Decrement loop counter
    decq %rax
    jne .Lvector_loop

.Lskip_vector:
    # Handle the single remaining element if rcx == 1
    testq %rcx, %rcx
    je .Ldone

    # Load one double from x
    movsd (%rsi), %xmm1
    # Load one double from y
    movsd (%rdx), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0

.Ldone:
    # Return value in xmm0
    ret

    .size dot, .-dot
