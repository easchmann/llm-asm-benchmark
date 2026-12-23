.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %rbx          # n
    movq %rsi, %rbp          # m
    movq %rdx, %r12          # C
    movq %rcx, %r13          # A

    # Broadcast alpha and beta to YMM registers (for vector use)
    vbroadcastsd %xmm0, %ymm0   # alpha
    vbroadcastsd %xmm1, %ymm1   # beta

    # Outer loop over i
    xorq %r14, %r14          # i = 0
.loop_i:
    cmpq %r14, %rbx
    jge .end_i

    # Compute pointer to row i of A: Ai = A + i*m
    movq %r14, %rax
    imulq %rbp, %rax         # i*m
    leaq (%r13,%rax,8), %rsi # Ai

    # Inner loop over j from 0 to i
    xorq %r15, %r15          # j = 0
.loop_j:
    cmpq %r15, %r14
    jg .end_j

    # Compute pointer to row j of A: Aj = A + j*m
    movq %r15, %rax
    imulq %rbp, %rax         # j*m
    leaq (%r13,%rax,8), %rdi # Aj

    # Dot product of Ai and Aj (length m)
    vxorpd %ymm2, %ymm2, %ymm2   # clear accumulator

    xorq %rax, %rax          # k = 0
    movq %rbp, %rcx
    shrq $2, %rcx            # rcx = m/4
    testq %rcx, %rcx
    jz .hadd

.vector_k_loop:
    vmovupd (%rsi,%rax,8), %ymm3   # load 4 doubles from Ai
    vmovupd (%rdi,%rax,8), %ymm4   # load 4 doubles from Aj
    vmulpd %ymm4, %ymm3, %ymm3     # multiply
    vaddpd %ymm3, %ymm2, %ymm2     # accumulate
    addq $4, %rax
    decq %rcx
    jnz .vector_k_loop

.hadd:
    # Horizontal sum of ymm2 -> xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Scalar remainder loop
    cmpq %rax, %rbp
    jge .dot_done
.scalar_loop:
    vmovsd (%rsi,%rax,8), %xmm3
    vmovsd (%rdi,%rax,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rax
    cmpq %rax, %rbp
    jl .scalar_loop

.dot_done:
    # Compute C index: i*n + j
    movq %r14, %rax
    imulq %rbx, %rax         # i*n
    addq %r15, %rax          # +j

    # Load C[i][j]
    vmovsd (%r12,%rax,8), %xmm3

    # beta * C[i][j] + alpha * dot
    vmulsd %xmm1, %xmm3, %xmm3   # beta * C_ij
    vmulsd %xmm0, %xmm2, %xmm2   # alpha * dot
    vaddsd %xmm3, %xmm2, %xmm2   # result

    # Store back
    vmovsd %xmm2, (%r12,%rax,8)

    # Next j
    incq %r15
    jmp .loop_j

.end_j:
    # Next i
    incq %r14
    jmp .loop_i

.end_i:
    # Clean up YMM state to avoid AVX-SSE transition penalty
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size syrk, .-syrk
