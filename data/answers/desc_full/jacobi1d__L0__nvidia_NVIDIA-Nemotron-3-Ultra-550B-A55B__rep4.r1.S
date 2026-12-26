.section .rodata
.align 32
.Linv3:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14

    # Load constant 1/3 into vector and scalar registers
    vmovapd .Linv3(%rip), %ymm4      # 4 x 1/3
    vmovsd  .Linv3(%rip), %xmm5      # scalar 1/3

    # Initialize pointers: input = A, output = B
    mov %rdx, %r8                    # %r8 = current input
    mov %rcx, %r9                    # %r9 = current output

    # Total updates = 2 * tsteps
    shl %rdi                         # %rdi = 2 * tsteps

.Louter_loop:
    # Stencil update from %r8 (input) to %r9 (output)
    mov $1, %r11                     # i = 1
    mov %rsi, %r10
    sub $5, %r10                     # %r10 = n - 5 (vector loop limit)
    cmp $1, %r10
    jl .Lscalar_setup                # if n-5 < 1, skip vector loop

    # Vector loop base pointers
    lea -8(%r8), %r12                # base for input[i-1]
    mov %r8, %r13                    # base for input[i]
    lea 8(%r8), %r14                 # base for input[i+1]

.Lvec_loop:
    vmovupd (%r12,%r11,8), %ymm0     # load input[i-1 .. i+2]
    vmovupd (%r13,%r11,8), %ymm1     # load input[i   .. i+3]
    vmovupd (%r14,%r11,8), %ymm2     # load input[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0       # ymm0 = input[i-1] + input[i]
    vaddpd %ymm2, %ymm0, %ymm0       # ymm0 = input[i-1] + input[i] + input[i+1]
    vmulpd %ymm4, %ymm0, %ymm0       # multiply by 1/3
    vmovupd %ymm0, (%r9,%r11,8)      # store to output[i .. i+3]
    add $4, %r11                     # i += 4
    cmp %r10, %r11
    jle .Lvec_loop                   # while i <= n-5

.Lscalar_setup:
    mov %rsi, %r10
    dec %r10                         # %r10 = n - 1 (last valid index is n-2)

.Lscalar_loop:
    cmp %r10, %r11
    jge .Lupdate_done                # if i >= n-1, done
    vmovsd (%r8,%r11,8), %xmm0       # input[i]
    vmovsd -8(%r8,%r11,8), %xmm1     # input[i-1]
    vmovsd 8(%r8,%r11,8), %xmm2      # input[i+1]
    vaddsd %xmm0, %xmm1, %xmm1       # xmm1 = input[i-1] + input[i]
    vaddsd %xmm2, %xmm1, %xmm1       # xmm1 = input[i-1] + input[i] + input[i+1]
    vmulsd %xmm5, %xmm1, %xmm1       # multiply by 1/3
    vmovsd %xmm1, (%r9,%r11,8)       # store to output[i]
    inc %r11
    jmp .Lscalar_loop

.Lupdate_done:
    # Swap input and output pointers for next update
    mov %r8, %r10
    mov %r9, %r8
    mov %r10, %r9

    dec %rdi                         # decrement update counter
    jnz .Louter_loop                 # repeat until 2*tsteps updates done

    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12

    ret
.size jacobi1d, .-jacobi1d
