.section .rodata
.align 32
const_0_2_vec:
    .double 0.2, 0.2, 0.2, 0.2
const_0_2_scalar:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps (2 * tsteps)
    shlq    $1, %rdi

    # Compute vector limit: rax = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax

    # Compute scalar limit (n-1) in r13
    movq    %rsi, %r13
    decq    %r13

    # Load 0.2 broadcast into ymm15
    vmovapd const_0_2_vec(%rip), %ymm15

half_step_loop:
    # Row count (number of interior rows) = n-2
    movq    %rsi, %r8
    subq    $2, %r8

    # rdx = source, rcx = destination for this half-step
    # Initialize row pointers for first interior row (i=1)
    # r10 = source + 1 * n * 8
    leaq    (%rdx,%rsi,8), %r10
    # rbx = source + 0 * n * 8
    movq    %rdx, %rbx
    # r12 = source + 2 * n * 8
    leaq    (%rdx,%rsi,8), %r12
    leaq    (%r12,%rsi,8), %r12
    # r11 = destination + 1 * n * 8
    leaq    (%rcx,%rsi,8), %r11

    # Row loop
    testq   %r8, %r8
    jz      end_row_loop

row_loop:
    # Column index j = 1
    movq    $1, %r9

    # Vectorized part: while j < vector_limit (rax)
    cmpq    %rax, %r9
    jge     scalar_loop

vector_loop:
    # ymm0 = center (row i, columns j..j+3)
    vmovupd (%r10,%r9,8), %ymm0
    # ymm1 = left (columns j-1..j+2)
    vmovupd -8(%r10,%r9,8), %ymm1
    # ymm2 = right (columns j+1..j+4)
    vmovupd 8(%r10,%r9,8), %ymm2

    # Sum: center + left + right
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    # Add row i-1 (rbx)
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Add row i+1 (r12)
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to destination (r11)
    vmovupd %ymm0, (%r11,%r9,8)

    # Next 4 columns
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      vector_loop

scalar_loop:
    # Scalar part: while j < n-1 (r13)
    cmpq    %r13, %r9
    jge     end_scalar_loop

    # Load center
    movsd   (%r10,%r9,8), %xmm0
    # Add left
    addsd   -8(%r10,%r9,8), %xmm0
    # Add right
    addsd   8(%r10,%r9,8), %xmm0
    # Add up (row i-1)
    addsd   (%rbx,%r9,8), %xmm0
    # Add down (row i+1)
    addsd   (%r12,%r9,8), %xmm0
    # Multiply by 0.2
    mulsd   const_0_2_scalar(%rip), %xmm0
    # Store
    movsd   %xmm0, (%r11,%r9,8)

    # Next column
    incq    %r9
    jmp     scalar_loop

end_scalar_loop:
    # Advance row pointers by one row (8*n bytes)
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    # Next row
    decq    %r8
    jnz     row_loop

end_row_loop:
    # Swap source and destination pointers
    xchgq   %rdx, %rcx

    # Next half-step
    decq    %rdi
    jnz     half_step_loop

    # Epilogue
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
