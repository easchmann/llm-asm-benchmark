    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Convert to total half-steps (2*tsteps)
    addq %rdi, %rdi          # rdi = 2*tsteps

    # Load constant 3.0 into ymm2 once
    # (Could use .rodata; do it here using a register if needed)
    # We'll place 3.0 in ymm2 using vbroadcastsd from memory
    # For simplicity, we'll use a register to store vs.
    # We'll construct 3.0 in ymm2 via broadcast from xmm.
    vmovapd .Lthree, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Calculate vector end: r8 = 1 + ((n-2) & -4)
    movq %rsi, %rax          # rax = n
    subq $2, %rax            # n-2
    andq $-4, %rax           # (n-2) & -4
    leaq 1(%rax), %r8        # r8 = 1 + that
    # r9 = n-1 (interior end bound)
    leaq -1(%rsi), %r9

loop_half_steps:
    # Ensure we have half-steps left
    testq %rdi, %rdi
    jle .done

    # Source in rdx, dest in rcx
    # Vector loop: i = 1
    movq $1, %rax
    cmpq %r8, %rax
    jge .scalar_part         # skip vector if r8 <= 1

vector_loop:
    # Load three consecutive vectors from source: src[i-1..i+2]
    # src[i-1] at rdx + 8*rax - 8
    # src[i]   at rdx + 8*rax
    # src[i+1] at rdx + 8*rax + 8
    vmovupd -8(%rdx,%rax,8), %ymm0  # ymm0 = src[i-1..i+2]
    vaddpd (%rdx,%rax,8), %ymm0, %ymm0  # + src[i..i+3]
    vaddpd 8(%rdx,%rax,8), %ymm0, %ymm0  # + src[i+1..i+4]
    vdivpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    # store to dst[i..i+3]

    addq $4, %rax
    cmpq %r8, %rax
    jl vector_loop

scalar_part:
    # scalar i from rax to r9-1
    cmpq %r9, %rax
    jge .swap_and_next      # if i >= n-1, done scalar

scalar_loop:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    movsd -8(%rdx,%rax,8), %xmm0
    addsd (%rdx,%rax,8), %xmm0
    addsd 8(%rdx,%rax,8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%rcx,%rax,8)

    incq %rax
    cmpq %r9, %rax
    jl scalar_loop

swap_and_next:
    # swap rdx and rcx
    xchgq %rdx, %rcx
    decq %rdi
    jmp loop_half_steps

.done:
    vzeroupper
    ret

.section .rodata
.align 8
.Lthree:
    .double 3.0
    .size jacobi1d, .-jacobi1d
