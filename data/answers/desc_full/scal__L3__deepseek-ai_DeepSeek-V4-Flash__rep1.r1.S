    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments: rdi = n (long), rsi = a (double), rdx = x (double*)
    # Use AVX2 to process 4 doubles at a time.

    # Broadcast a into a YMM register
    vbroadcastsd %xmm1, %ymm0     # ymm0 = {a, a, a, a}

    # Check if n >= 4
    cmp $4, %rdi
    jl  .Lscalar_only             # if n < 4, skip vector loop

    # Vector loop over groups of 4
    movq  %rdx, %rax              # rax = x (current pointer)
    movq  %rdi, %rcx              # rcx = n
    shrq  $2, %rcx                # rcx = n / 4 (number of full groups)
    
    .Lvector_loop:
        vmovupd (%rax), %ymm1     # load 4 doubles
        vmulpd %ymm0, %ymm1, %ymm1 # multiply by a
        vmovupd %ymm1, (%rax)     # store back
        addq $32, %rax            # advance 32 bytes (4 doubles)
        decq  %rcx
        jnz   .Lvector_loop

    # Compute remainder = n % 4
    movq  %rdi, %rcx
    andq  $3, %rcx                # rcx = n % 4
    jz    .Ldone                  # if remainder = 0, done

    # Scalar loop for remaining elements
    # rdx points to original start; but we need to offset by 4*floor(n/4)
    leaq  (%rdx,%rdi,8), %rdx     # set rdx = x + n*8 (end)
    subq  %rcx, %rdx              # move back remainder*8 -> points to first remainder element
    subq  %rcx, %rdx              # we already added n*8; need to go back (n-remainder)*8 = full groups*8
    # Simpler: compute offset directly
    movq  %rdi, %r8
    andq  $-4, %r8                # r8 = n & ~3 -> number of elements processed
    leaq  (%rdx,%r8,8), %rdx      # rdx = x + processed*8

.Lscalar_loop:
        vmovsd (%rdx), %xmm2      # load double
        vmulsd %xmm1, %xmm2, %xmm2 # multiply by a
        vmovsd %xmm2, (%rdx)      # store back
        addq  $8, %rdx
        decq  %rcx
        jnz   .Lscalar_loop
    jmp .Ldone

.Lscalar_only:
    # n < 4, just scalar loop
    movq  %rdi, %rcx
    movq  %rdx, %rax
.Lscalar_loop2:
        vmovsd (%rax), %xmm2
        vmulsd %xmm1, %xmm2, %xmm2
        vmovsd %xmm2, (%rax)
        addq  $8, %rax
        decq  %rcx
        jnz   .Lscalar_loop2

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
