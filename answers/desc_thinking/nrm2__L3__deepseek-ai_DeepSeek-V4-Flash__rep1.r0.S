/* nrm2: Euclidean norm of a vector
   double nrm2(long n, const double *x) */

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n (long)
    # rsi = x (pointer to double)

    xorps %xmm0, %xmm0          # sum = 0.0 (accumulator)

    # Handle scalar remainder if n is not a multiple of 4
    mov %rdi, %rcx              # rcx = n
    and $3, %rcx                # rcx = n % 4 (remainder)
    je .Lloop4                  # if remainder == 0, skip scalar part

.Lscalar:
    movsd (%rsi), %xmm1         # load x[i]
    mulsd %xmm1, %xmm1          # square it
    addsd %xmm1, %xmm0          # sum += x[i]^2
    add $8, %rsi                # advance pointer
    dec %rcx
    jne .Lscalar

.Lloop4:
    # Process 4 elements at a time using SSE2
    mov %rdi, %rcx              # rcx = n
    shr $2, %rcx                # rcx = n / 4 (number of 4-vector chunks)
    je .Ldone

    xorps %xmm2, %xmm2          # accumulator for 4-wide squared sums

.Lloop4_body:
    movupd (%rsi), %xmm1        # load 2 doubles
    mulpd %xmm1, %xmm1          # square each
    addpd %xmm1, %xmm2          # sum into accumulator

    movupd 16(%rsi), %xmm3      # load next 2 doubles
    mulpd %xmm3, %xmm3          # square each
    addpd %xmm3, %xmm2          # sum into accumulator

    add $32, %rsi               # advance by 4 doubles
    dec %rcx
    jne .Lloop4_body

    # Horizontal add of the two 2-element lanes in xmm2
    movapd %xmm2, %xmm1
    unpckhpd %xmm2, %xmm1       # get upper lane
    addsd %xmm1, %xmm0          # add to scalar sum
    movapd %xmm2, %xmm1
    unpcklpd %xmm2, %xmm1       # get lower lane
    addsd %xmm1, %xmm0          # add to scalar sum

.Ldone:
    sqrtsd %xmm0, %xmm0         # sqrt(sum)
    ret

    .size nrm2, .-nrm2
