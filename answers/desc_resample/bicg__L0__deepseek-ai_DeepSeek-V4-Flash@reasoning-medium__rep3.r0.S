.text
.globl bicg
.type bicg, @function
bicg:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into registers
    movq %rdi, %rbx         # m
    movq %rsi, %r12         # n
    movq %rdx, %r13         # A
    movq %rcx, %r14         # s
    movq %r8,  %r15         # q
    movq %r9,  %rbp         # p
    movq 56(%rsp), %rax     # r (7th argument, after 6 pushes)

    # Zero the s array
    vxorpd %ymm0, %ymm0, %ymm0           # integer zero in ymm0
    movq %rbx, %r11
    subq $4, %r11                         # r11 = m - 4 (last vector start)
    xorq %r10, %r10                       # j = 0
    cmpq %r11, %r10
    jg .Lzero_rem                         # if j > m-4, skip vector loop

.Lzero_vec_loop:
    vmovupd %ymm0, (%r14,%r10,8)          # s[j..j+3] = 0
    addq $4, %r10
    cmpq %r11, %r10
    jle .Lzero_vec_loop

.Lzero_rem:
    cmpq %rbx, %r10
    jge .Lzero_done
.Lzero_rem_loop:
    vmovsd %xmm0, (%r14,%r10,8)           # s[j] = 0
    incq %r10
    cmpq %rbx, %r10
    jl .Lzero_rem_loop
.Lzero_done:

    # Outer loop over i = 0..n-1
    xorq %rsi, %rsi                       # i = 0
.Louter:
    cmpq %r12, %rsi
    jge .Ldone

    # Broadcast r[i] to ymm1
    vbroadcastsd (%rax,%rsi,8), %ymm1

    # Zero accumulators for q[i]
    vxorpd %ymm5, %ymm5, %ymm5            # vector qacc
    vxorpd %xmm8, %xmm8, %xmm8            # scalar qacc (for remainder)

    # Compute base pointer for A row: A + i*m*8
    movq %rsi, %rcx
    imulq %rbx, %rcx                      # i * m
    leaq (%r13,%rcx,8), %rdx              # row_ptr = A + i*m*8

    # Determine vector loop bound
    movq %rbx, %r11
    subq $4, %r11                         # m-4
    xorq %r10, %r10                       # j = 0
    cmpq %r11, %r10
    jg .Linner_rem

.Linner_vec_loop:
    # Load A[ i*m + j ] (4 doubles)
    vmovupd (%rdx,%r10,8), %ymm2

    # qacc_vec += A_vec * p[j]
    vmovupd (%rbp,%r10,8), %ymm6          # p_vec
    vmulpd %ymm6, %ymm2, %ymm7
    vaddpd %ymm7, %ymm5, %ymm5

    # s[j] += A_vec * r[i]
    vmulpd %ymm1, %ymm2, %ymm3
    vmovupd (%r14,%r10,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%r10,8)

    addq $4, %r10
    cmpq %r11, %r10
    jle .Linner_vec_loop

.Linner_rem:
    cmpq %rbx, %r10
    jge .Linner_done

.Linner_rem_loop:
    # Process one element: A[i*m+j]
    movsd (%rdx,%r10,8), %xmm0            # Aij

    # qacc_scalar += Aij * p[j]
    movsd (%rbp,%r10,8), %xmm6            # p[j]
    vmulsd %xmm6, %xmm0, %xmm6
    vaddsd %xmm6, %xmm8, %xmm8

    # s[j] += r[i] * Aij
    movsd (%rdx,%r10,8), %xmm0            # reload Aij
    vmulsd %xmm1, %xmm0, %xmm0            # Aij * r[i]
    vaddsd (%r14,%r10,8), %xmm0, %xmm0    # add old s[j]
    vmovsd %xmm0, (%r14,%r10,8)

    incq %r10
    cmpq %rbx, %r10
    jl .Linner_rem_loop

.Linner_done:
    # Horizontal sum of vector qacc (ymm5)
    vextractf128 $1, %ymm5, %xmm6         # upper 2 doubles
    vaddpd %xmm6, %xmm5, %xmm5            # low2 + high2
    vhaddpd %xmm5, %xmm5, %xmm5           # total in both lanes
    # Add scalar remainder
    vaddsd %xmm8, %xmm5, %xmm5
    vmovsd %xmm5, (%r15,%rsi,8)           # q[i] = result

    incq %rsi
    jmp .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size bicg, .-bicg
