    .text
    .globl dot
    .type dot, @function

dot:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments:
    # rdi = n, rsi = x, rdx = y
    movq %rdi, %r13          # r13 = n (original)
    movq %rsi, %rbx          # rbx = x
    movq %rdx, %r12          # r12 = y

    # Compute n4 = n / 4 and rem = n % 4
    movq %r13, %rax
    shrq $2, %rax            # rax = n / 4
    movq %rax, %r14          # r14 = n4
    andq $3, %r13            # r13 = rem (n % 4)

    # Zero main accumulator
    vxorps %ymm2, %ymm2, %ymm2

    # Main AVX loop: process 4 doubles per iteration
    testq %r14, %r14
    jz .L_main_done

    movq %rbx, %rax          # current x pointer
    movq %r12, %rdx          # current y pointer
    movq %r14, %rcx          # loop counter

.L_main_loop:
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $32, %rax
    addq $32, %rdx
    decq %rcx
    jnz .L_main_loop

.L_main_done:
    # Horizontal reduction of %ymm2 into xmm0 (scalar)
    vextractf128 $1, %ymm2, %xmm1    # get upper 128 bits into xmm1
    vaddpd %xmm1, %xmm2, %xmm0        # add upper to lower, result in xmm0 lower 128
    
    # Now xmm0 has [a0+a2, a1+a3]
    vmovapd %xmm0, %xmm1              # copy
    vpshufd $0x4E, %xmm0, %xmm2       # swap pairs: xmm2 = [a1+a3, a0+a2]
    vaddpd %xmm2, %xmm0, %xmm0        # xmm0 = [a0+a2+a1+a3, a1+a3+a0+a2]
    
    # Now just take the low double
    movq %xmm0, %rax                  # move low double to rax
    movq %rax, %xmm0                  # and back to xmm0 low
    
    # We now have the scalar result in xmm0

    # Remainder handling: rem = r13 (0..3)
    # Use a separate accumulator xmm4 (zeroed)
    vxorps %xmm4, %xmm4, %xmm4

    # Compute offset for remainder: n4 * 32 bytes
    movq %r14, %rax
    shlq $5, %rax            # rax = n4 * 32
    addq %rax, %rbx          # rbx = x + n4*32
    addq %rax, %r12          # r12 = y + n4*32

    # Handle rem >= 2: process pairs (2 doubles at a time)
    cmpq $2, %r13
    jl .L_rem_scalar

    # rem/2 iterations (will be 1 if rem >= 2)
    movq %rbx, %rax
    movq %r12, %rdx
    movupd (%rax), %xmm1
    movupd (%rdx), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm4

    # Advance pointers for remaining scalar
    addq $16, %rbx
    addq $16, %r12
    subq $2, %r13

.L_rem_scalar:
    # Handle remaining 1 element if rem == 1
    cmpq $1, %r13
    jl .L_rem_done

    movsd (%rbx), %xmm1
    movsd (%r12), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm4

.L_rem_done:
    # Add remainder sum to main result
    addsd %xmm4, %xmm0

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size dot, .-dot
