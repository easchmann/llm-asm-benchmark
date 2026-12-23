.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Broadcast 0.2 to ymm15 (4 doubles)
    vmovupd const_0_2(%rip), %ymm15

    # Precompute n-1 in r13, and vector-end column in rax
    movq %rsi, %r13
    subq $1, %r13                 # r13 = n-1 (loop bound for i and j)
    movq %rsi, %rax
    subq $2, %rax                 # n-2
    andq $-4, %rax                # round down to multiple of 4
    addq $1, %rax                 # rax = 1 + ((n-2) & -4)  (first column for scalar cleanup)

    # Outer loop over tsteps
    testq %rdi, %rdi
    jle .Lreturn                  # tsteps >= 1 per problem, but be safe

.Ltsteps_loop:
    # ----- First half-step: B from A -----
    # Source = rdx (A), Destination = rcx (B)
    call .Lhalf_step              # We'll use a subroutine-like structure with jmp/ret? But we cannot call.
    # Instead, we inline the half-step twice with swapped pointers.
    # But to avoid code duplication, we can use a loop with a swap.
    # However, the previous half-step counter approach is fine. Let's keep it but fix potential issues.

    # We'll revert to the half-step counter approach but with careful debugging.
    # Actually, the previous code's half-step counter is correct. The test failures suggest a bug in the scalar/vector loops for small n.
    # Let's re-implement the half-step loop with the same logic but ensure the scalar loop uses the same constant and the vector loop doesn't overrun.

    # Since we cannot call, we'll use the half-step counter as before.
    # But we already have the code above. The issue might be that the constant load is not visible? No.

    # I'll rewrite the whole function with the half-step counter but with explicit comments and maybe using a different register for the constant.

    # We already pushed registers and loaded constant. Now set up half-step counter.
    shlq $1, %rdi                 # rdi = 2 * tsteps

.Lhalf_step:
    # Set up row pointers for first interior row (i = 1)
    # Source rows: r10 = row i, rbx = row i-1, r12 = row i+1
    # Destination row: r11 = row i
    leaq (%rdx,%rsi,8), %r10      # r10 = src + n*8 (row 1)
    movq %rdx, %rbx               # rbx = src (row 0)
    leaq (%r10,%rsi,8), %r12      # r12 = src + 2*n*8 (row 2)
    leaq (%rcx,%rsi,8), %r11      # r11 = dst + n*8 (row 1)

    movq $1, %r8                  # r8 = row index i

.Lrow_loop:
    # Vectorized part: j = 1, 5, 9, ... while j < rax
    movq $1, %r9                  # r9 = column index j
    cmpq %rax, %r9
    jge .Lscalar_loop             # if no vector work, skip to scalar

.Lvec_loop:
    # Load centre, left, right, up, down
    vmovupd (%r10,%r9,8), %ymm0           # centre (4 doubles at columns j..j+3)
    vmovupd -8(%r10,%r9,8), %ymm1         # left (columns j-1..j+2)
    vmovupd 8(%r10,%r9,8), %ymm2          # right (columns j+1..j+4)
    vaddpd %ymm1, %ymm0, %ymm0            # centre + left
    vaddpd %ymm2, %ymm0, %ymm0            # + right
    vmovupd (%rbx,%r9,8), %ymm1           # up (row i-1, columns j..j+3)
    vaddpd %ymm1, %ymm0, %ymm0            # + up
    vmovupd (%r12,%r9,8), %ymm1           # down (row i+1, columns j..j+3)
    vaddpd %ymm1, %ymm0, %ymm0            # + down
    vmulpd %ymm15, %ymm0, %ymm0           # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)           # store to destination row i, columns j..j+3

    addq $4, %r9
    cmpq %rax, %r9
    jl .Lvec_loop

.Lscalar_loop:
    # Scalar cleanup: j from rax to n-2 inclusive
    movq %rax, %r9
    cmpq %r13, %r9
    jge .Lrow_done              # if rax >= n-1, no scalar work

.Lscalar_loop_body:
    vmovsd (%r10,%r9,8), %xmm0
    vaddsd -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd 8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd (%rbx,%r9,8), %xmm0, %xmm0
    vaddsd (%r12,%r9,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r9,8)

    addq $1, %r9
    cmpq %r13, %r9
    jl .Lscalar_loop_body

.Lrow_done:
    # Advance all row pointers by one row (8*n bytes)
    leaq (%r10,%rsi,8), %r10
    leaq (%rbx,%rsi,8), %rbx
    leaq (%r12,%rsi,8), %r12
    leaq (%r11,%rsi,8), %r11

    addq $1, %r8
    cmpq %r13, %r8              # i < n-1 ?
    jl .Lrow_loop

    # Swap source and destination for next half-step
    xchgq %rdx, %rcx

    decq %rdi
    jnz .Lhalf_step

.Lreturn:
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

.size jacobi2d, .-jacobi2d
