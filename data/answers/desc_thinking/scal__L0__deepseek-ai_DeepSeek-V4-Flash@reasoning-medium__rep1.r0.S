    .text
    .globl scal
    .type scal, @function

# void scal(long n, double a, double *x)
#   rdi = n,  xmm0 = a,  rdx = x
#   x[i] = a * x[i] for i = 0..n-1
scal:
    # Duplicate a into both halves of xmm0 so we can process 2 at a time
    punpcklqdq %xmm0, %xmm0

    # If n < 2, only a possible single element remains
    cmpq $2, %rdi
    jl .Ltail

    # Main loop: process 2 doubles per iteration
.Lloop:
    movupd (%rdx), %xmm1     # load 2 doubles
    mulpd  %xmm0, %xmm1      # multiply by a
    movupd %xmm1, (%rdx)     # store result

    addq $16, %rdx           # advance pointer by 2 doubles
    subq $2, %rdi            # decrease counter
    cmpq $2, %rdi
    jge .Lloop

.Ltail:
    # Handle the remaining 0 or 1 element
    cmpq $0, %rdi
    je .Ldone

    movsd (%rdx), %xmm1      # load single double
    mulsd %xmm0, %xmm1       # scalar multiply
    movsd %xmm1, (%rdx)      # store

.Ldone:
    ret
