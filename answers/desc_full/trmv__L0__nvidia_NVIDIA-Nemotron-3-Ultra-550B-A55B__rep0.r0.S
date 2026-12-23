.section .text
.globl trmv
.type trmv, @function
trmv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = L
    movq %rdx, %r14          # r14 = x
    movq %rcx, %r15          # r15 = y

    # Compute row stride in bytes: stride = n * 8
    movq %r12, %r11
    salq $3, %r11            # r11 = stride

    # L_row pointer starts at L
    movq %r13, %rax          # rax = L_row
    # Outer loop index i = 0
    xorq %rbx, %rbx          # rbx = i

    # Handle n <= 0 (though spec says n >= 1)
    testq %r12, %r12
    jle .Lend

.Louter:
    # limit = i + 1 (number of elements in row i)
    leaq 1(%rbx), %rcx       # rcx = limit

    # Zero vector accumulator
    vxorpd %ymm2, %ymm2, %ymm2

    # Vectorized loop limit (multiple of 4)
    movq %rcx, %r8
    andq $-4, %r8            # r8 = limit_vec

    # Inner loop index j = 0
    xorq %rdx, %rdx          # rdx = j

    # Check if vector loop has any iterations
    cmpq %r8, %rdx
    jge .Lvector_done

.Lvector_loop:
    # Load x[j..j+3] (4 doubles) -> ymm0
    vmovupd (%r14,%rdx,8), %ymm0

    # Load L_row[j..j+3] -> ymm1 (two 128-bit loads + insert)
    vmovupd (%rax,%rdx,8), %xmm1
    vmovupd 16(%rax,%rdx,8), %xmm3
    vinsertf128 $1, %xmm3, %ymm1, %ymm1

    # Multiply and accumulate
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2

    # Next j
    addq $4, %rdx
    cmpq %r8, %rdx
    jl .Lvector_loop

.Lvector_done:
    # Horizontal sum of ymm2 -> xmm2 (low 64 bits)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    # Scalar remainder loop for j = limit_vec .. limit-1
.Lscalar_loop:
    cmpq %rcx, %rdx
    jge .Lstore

    vmovsd (%r14,%rdx,8), %xmm3        # x[j]
    vmulsd (%rax,%rdx,8), %xmm3, %xmm3 # * L_row[j]
    vaddsd %xmm3, %xmm2, %xmm2         # accumulate
    incq %rdx
    jmp .Lscalar_loop

.Lstore:
    # Store result y[i]
    vmovsd %xmm2, (%r15,%rbx,8)

    # Advance to next row
    addq %r11, %rax          # L_row += stride
    incq %rbx                # i++
    cmpq %r12, %rbx
    jl .Louter

.Lend:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
