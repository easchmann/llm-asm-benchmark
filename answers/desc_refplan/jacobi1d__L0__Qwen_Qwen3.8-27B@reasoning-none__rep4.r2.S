    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
.Ldouble3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .section .text

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # half_steps = 2 * tsteps
    leaq rdi, [rdi + rdi]       # rdi = 2 * tsteps

    # Compute r8 = 1 + ((n - 2) & -4)
    # n is in rsi
    leaq rax, [rsi - 2]         # rax = n - 2
    andq rax, $-4                # rax = (n-2) & -4
    leaq r8, [rax + 1]          # r8 = 1 + ((n-2) & -4)

    # Compute r9 = n - 1
    leaq r9, [rsi - 1]          # r9 = n - 1

    # Load 3.0 into ymm2
    movdqa ymm2, [rip + .Ldouble3]

    # Main loop over half-steps
.half_step_loop:
    testq rdi, rdi
    jle .end_half_steps

    # rdx = src, rcx = dst
    # Vector part: i from 1 while i < r8, step 4
    movq rax, $1               # i = 1
    cmpq rax, r8
    jge .scalar_part

.vec_part_loop:
    # i is in rax
    # src + 8*i - 8
    movdqu ymm0, [rdx + rax*8 - 8]
    movdqu ymm1, [rdx + rax*8]
    movdqu ymm3, [rdx + rax*8 + 8]

    # ymm0 + ymm1 + ymm3
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3

    # Divide by 3.0
    vdivpd ymm0, ymm0, ymm2

    # Store to dst + 8*i
    movdqu [rcx + rax*8], ymm0

    # Advance i by 4
    addq rax, $4
    cmpq rax, r8
    jl .vec_part_loop

    # vzeroupper will be called at the end before ret

.scalar_part:
    # Scalar part: i while i < r9 (n-1)
    # If we came from vector part, rax is at r8 or beyond.
    # If vector part was skipped, rax = 1.

    cmpq rax, r9
    jge .half_step_done

.scalar_loop:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # Load three doubles
    movsd xmm0, [rdx + rax*8 - 8]    # src[i-1]
    movsd xmm1, [rdx + rax*8]        # src[i]
    movsd xmm2, [rdx + rax*8 + 8]    # src[i+1]

    addsd xmm0, xmm0, xmm1
    addsd xmm0, xmm0, xmm2

    # Divide by 3.0
    divsd xmm0, [rip + .Ldouble3]

    movsd [rcx + rax*8], xmm0

    incq rax
    cmpq rax, r9
    jl .scalar_loop

.half_step_done:
    # Swap src and dst
    xchgq rdx, rcx
    decq rdi
    jmp .half_step_loop

.end_half_steps:
    # After even number of half-steps, rdx and rcx are back to original A and B

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
