    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments: rdi = n (long), rsi = a (double), rdx = x (double*)
    # We will use AVX/AVX2 for processing. 
    # We will process 4 doubles at a time using YMM registers.
    # We will handle any remainder with scalar code.

    # Broadcast a into a YMM register (ymm0) for vectorized multiply.
    vbroadcastsd %xmm1, %ymm0   # ymm0 = {a, a, a, a} (as doubles)

    # Check if n >= 4
    cmp $4, %rdi
    jl  .Lscalar_loop            # if n < 4, jump to scalar

    # Main vector loop: process blocks of 4 elements
    movq %rdx, %rax              # rax = x (current pointer)
    movq %rdi, %rcx              # rcx = n (original count)
    shrq $2, %rcx                # rcx = n / 4 (number of full groups)
    test %rcx, %rcx
    je  .Lvector_done            # if n >= 4 but no full groups? (n>=4 but rcx=0 impossible, but safe)

    # Process rcx groups of 4
    .Lvector_loop:
        vmovupd (%rax), %ymm1    # load 4 doubles
        vmulpd %ymm0, %ymm1, %ymm1 # multiply by a
        vmovupd %ymm1, (%rax)    # store back
        addq $32, %rax           # advance by 4*8 = 32 bytes
        decq %rcx
        jnz .Lvector_loop

.Lvector_done:
    # Compute remainder = n % 4
    movq %rdi, %rcx
    andq $3, %rcx                # rcx = n % 4
    test %rcx, %rcx
    jz  .Ldone                    # if remainder = 0, done

    # Scalar loop for remainder elements (1..3)
    # Now rdx still points to the original start; we need to offset.
    # But our loop already advanced rax to the current position. We'll use rax.
    movq %rax, %rdx              # rdx = current position (start of remainder)
    .Lscalar_loop:
        vmulsd %xmm1, (%rdx), %xmm2   # load double, multiply by a (scalar)
        vmovsd %xmm2, (%rdx)          # store back
        addq $8, %rdx
        decq %rcx
        jnz .Lscalar_loop

.Ldone:
    vzeroupper                     # clear upper YMM state (good practice)
    ret
.size scal, .-scal
