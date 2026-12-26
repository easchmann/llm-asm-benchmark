.globl syrk
.section .text

syrk:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Save arguments
    movq %rdi, %rbp          # n
    movq %rsi, %rbx          # m
    movq %rcx, %r12          # A
    movq %rdx, %r13          # C
    movsd %xmm0, %xmm10      # alpha
    movsd %xmm1, %xmm11      # beta

    # Broadcast alpha and beta for later use
    vbroadcastsd %xmm10, %ymm2
    vbroadcastsd %xmm11, %ymm3

    # Outer loop over i
    xorq %r10, %r10          # i = 0
.Louter_i:
    cmpq %rbp, %r10
    jge .Lend_outer

    # Compute row pointers
    imulq %rbx, %r10, %rax   # i * m
    leaq (%r12,%rax,8), %r8  # A_row_i = A + i*m*8

    imulq %rbp, %r10, %rax   # i * n
    leaq (%r13,%rax,8), %r9  # C_row_i = C + i*n*8

    # Middle loop over j
    xorq %r11, %r11          # j = 0
.Lmiddle_j:
    cmpq %r10, %r11
    jg .Lend_middle

    # Row pointer for A_j
    imulq %rbx, %r11, %rax   # j * m
    leaq (%r12,%rax,8), %r14 # A_row_j = A + j*m*8

    # Initialize accumulators
    vxorpd %ymm4, %ymm4, %ymm4   # vector accumulator
    vxorpd %xmm8, %xmm8, %xmm8   # scalar accumulator

    # Vectorized inner loop over k in steps of 4
    movq %rbx, %rcx          # k = m
    shrq $2, %rcx            # vector count = m/4
    testq %rcx, %rcx
    jz .Lhandle_remainder

    xorq %rdx, %rdx          # k = 0
.Lvec_loop:
    vmovupd (%r8,%rdx,8), %ymm5    # A[i][k..k+3]
    vmovupd (%r14,%rdx,8), %ymm6   # A[j][k..k+3]
    vmulpd %ymm6, %ymm5, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4
    addq $4, %rdx
    decq %rcx
    jnz .Lvec_loop

    # Horizontal reduce ymm4 -> xmm8
    vextractf128 $1, %ymm4, %xmm7
    vaddpd %xmm4, %xmm7, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm8, %xmm8

.Lhandle_remainder:
    # Remainder count = m % 4
    movq %rbx, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .Ldot_done

    # Use last vector position as starting point for k
    movq %rbx, %rdx
    subq %rcx, %rdx          # start = m - remainder

.Lrem_loop:
    movsd (%r8,%rdx,8), %xmm5
    movsd (%r14,%rdx,8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm8
    incq %rdx
    decq %rcx
    jnz .Lrem_loop

.Ldot_done:
    # Compute alpha * dot + beta * C[i][j]
    movsd (%r9,%r11,8), %xmm9      # C[i][j]
    mulsd %xmm11, %xmm9            # beta * C[i][j]
    mulsd %xmm10, %xmm8            # alpha * dot
    addsd %xmm8, %xmm9
    movsd %xmm9, (%r9,%r11,8)      # store result

    # Next j
    incq %r11
    jmp .Lmiddle_j

.Lend_middle:
    # Next i
    incq %r10
    jmp .Louter_i

.Lend_outer:
    # Restore and return
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
