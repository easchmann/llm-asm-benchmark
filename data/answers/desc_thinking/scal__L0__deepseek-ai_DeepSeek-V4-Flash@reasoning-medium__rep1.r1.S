    .text
    .globl scal
    .type scal, @function

# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x
#   x[i] = a * x[i] for i = 0..n-1
scal:
    # Broadcast a to both 64-bit halves of xmm0
    punpcklqdq %xmm0, %xmm0

    # If there are fewer than 2 elements, handle the tail directly.
    cmpq $2, %rdi
    jl  .Ltail

.Lloop:
    # Process 2 doubles at a time
    movupd (%rsi), %xmm1
    mulpd  %xmm0, %xmm1
    movupd %xmm1, (%rsi)

    addq $16, %rsi          # advance pointer by 2 doubles
    subq $2, %rdi           # decrease counter by 2
    cmpq $2, %rdi
    jge .Lloop

.Ltail:
    # Handle leftover 0 or 1 element
    cmpq $0, %rdi
    je  .Ldone

    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)

.Ldone:
    ret

.size scal, .-scal
